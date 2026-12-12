require "securerandom"
require "time"

module Payments
  module Infrastructure
    module Persistence
      class ActiveRecordRefundRepository
        include Application::Ports::RefundRepository

        REQUEST_SQL = "SELECT * FROM public.payment_request_refund(" \
          "$1::varchar, $2::uuid, $3::uuid, $4::uuid, $5::uuid, $6::uuid, " \
          "$7::varchar, $8::varchar, $9::uuid, $10::uuid, $11::uuid, $12::timestamptz, " \
          "$13::uuid, $14::uuid, $15::uuid, $16::bigint, $17::varchar, $18::varchar, " \
          "$19::varchar, $20::timestamptz)".freeze
        APPROVE_SQL = "SELECT * FROM public.payment_approve_refund(" \
          "$1::varchar, $2::uuid, $3::uuid, $4::uuid, $5::uuid, $6::uuid, " \
          "$7::varchar, $8::varchar, $9::uuid, $10::uuid, $11::uuid, $12::timestamptz, " \
          "$13::uuid, $14::uuid, $15::varchar, $16::timestamptz)".freeze
        CONTEXT_SQL = "SELECT * FROM public.payment_refund_execution_context(" \
          "$1::varchar, $2::uuid, $3::uuid, $4::uuid, $5::uuid, $6::uuid, " \
          "$7::varchar, $8::varchar, $9::uuid, $10::uuid, $11::uuid, $12::timestamptz, " \
          "$13::uuid, $14::uuid)".freeze
        EXECUTE_SQL = "SELECT * FROM public.payment_record_refund_execution(" \
          "$1::varchar, $2::uuid, $3::uuid, $4::uuid, $5::uuid, $6::uuid, " \
          "$7::varchar, $8::varchar, $9::uuid, $10::uuid, $11::uuid, $12::timestamptz, " \
          "$13::uuid, $14::uuid, $15::uuid, $16::varchar, $17::varchar, $18::varchar, " \
          "$19::varchar, $20::varchar, $21::timestamptz)".freeze

        def initialize(payment_mapper: PaymentMapper.new)
          @payment_mapper = payment_mapper
        end

        def request(
          payment:, organization_id:, branch_id:, order_id:, amount:, refund_method:,
          idempotency_key:, authorization:, session_secret:, now:, **
        )
          if guarded_runtime?
            row = RefundRecord.connection.raw_connection.exec_params(
              REQUEST_SQL,
              authority_parameters(session_secret, authorization) + [
                SecureRandom.uuid, order_id, payment.id.to_s, amount, payment.currency_code,
                refund_method, idempotency_key, now.iso8601(6)
              ]
            ).first
            return result_from_row(row)
          end

          existing = RefundRecord.find_by(
            organization_id: organization_id,
            branch_id: branch_id,
            request_idempotency_key: idempotency_key
          )
          return replay_request(existing, payment:, amount:, refund_method:) if existing

          pending_amount = RefundRecord.where(payment_id: payment.id.to_s)
            .where.not(status: "succeeded").sum(:amount)
          if amount > payment.successful_amount - payment.refunded_amount - pending_amount
            raise Domain::Errors::RuleViolation.new(
              "refundable_amount_exceeded", "Refund amount exceeds the unreserved refundable balance"
            )
          end
          record = RefundRecord.create!(
            id: SecureRandom.uuid,
            organization_id: organization_id,
            branch_id: branch_id,
            order_id: order_id,
            payment_id: payment.id.to_s,
            amount: amount,
            currency_code: payment.currency_code,
            refund_method: refund_method,
            status: "requested",
            request_idempotency_key: idempotency_key,
            requested_by_actor_id: authorization.actor_id,
            requested_at: now,
            created_at: now,
            updated_at: now
          )
          Result.new(refund: snapshot(record), replayed: false, audit_recorded: false)
        rescue ActiveRecord::RecordNotUnique
          existing = RefundRecord.find_by!(
            organization_id: organization_id,
            branch_id: branch_id,
            request_idempotency_key: idempotency_key
          )
          replay_request(existing, payment:, amount:, refund_method:)
        rescue ActiveRecord::RecordNotFound => error
          raise Application::Ports::RefundRepository::NotFound, cause: error
        rescue PG::Error => error
          raise mapped_database_error(error), cause: error
        end

        def approve(
          refund_id:, organization_id:, branch_id:, order_id:, idempotency_key:,
          authorization:, session_secret:, now:, **
        )
          if guarded_runtime?
            row = RefundRecord.connection.raw_connection.exec_params(
              APPROVE_SQL,
              authority_parameters(session_secret, authorization) + [
                refund_id, order_id, idempotency_key, now.iso8601(6)
              ]
            ).first
            return result_from_row(row)
          end

          record = scoped_refund(refund_id, organization_id, branch_id, order_id)
          existing = RefundApprovalRecord.find_by(payment_refund_id: record.id)
          if existing
            unless existing.idempotency_key == idempotency_key &&
                existing.actor_id == authorization.actor_id
              raise Domain::Errors::RuleViolation.new(
                "refund_approval_conflict", "Refund already has different approval evidence"
              )
            end
            return Result.new(refund: snapshot(record), replayed: true, audit_recorded: false)
          end
          Domain::Policies::RefundPolicy.transition(status: record.status, operation: "approve")
          RefundApprovalRecord.create!(
            id: SecureRandom.uuid,
            payment_refund_id: record.id,
            payment_id: record.payment_id,
            **authority_attributes(authorization),
            idempotency_key: idempotency_key,
            transaction_id: RefundApprovalRecord.connection.select_value("SELECT txid_current()"),
            approved_at: now,
            created_at: now,
            updated_at: now
          )
          record.update!(status: "approved", approved_at: now, updated_at: now)
          Result.new(refund: snapshot(record), replayed: false, audit_recorded: false)
        rescue ActiveRecord::RecordNotFound => error
          raise Application::Ports::RefundRepository::NotFound, cause: error
        rescue PG::Error => error
          raise mapped_database_error(error), cause: error
        end

        def find_for_execution(
          refund_id:, organization_id:, branch_id:, order_id:, authorization:,
          session_secret:, **
        )
          if guarded_runtime?
            row = RefundRecord.connection.raw_connection.exec_params(
              CONTEXT_SQL,
              authority_parameters(session_secret, authorization) + [ refund_id, order_id ]
            ).first
            return snapshot_from_row(row)
          end

          snapshot(scoped_refund(refund_id, organization_id, branch_id, order_id))
        rescue ActiveRecord::RecordNotFound => error
          raise Application::Ports::RefundRepository::NotFound, cause: error
        rescue PG::Error => error
          raise mapped_database_error(error), cause: error
        end

        def record_execution(
          refund_id:, organization_id:, branch_id:, order_id:, decision:, idempotency_key:,
          authorization:, session_secret:, now:, **
        )
          if guarded_runtime?
            row = RefundRecord.connection.raw_connection.exec_params(
              EXECUTE_SQL,
              authority_parameters(session_secret, authorization) + [
                refund_id, order_id, SecureRandom.uuid, decision.outcome,
                decision.evidence_digest, decision.external_reference_digest,
                decision.failure_code, idempotency_key, now.iso8601(6)
              ]
            ).first
            return result_from_row(row)
          end

          record = scoped_refund(refund_id, organization_id, branch_id, order_id)
          approval = RefundApprovalRecord.find_by!(payment_refund_id: record.id)
          if approval.actor_id == authorization.actor_id
            raise Domain::Errors::RuleViolation.new(
              "refund_executor_separation_required",
              "Refund approver and executor must be different actors"
            )
          end
          existing = RefundExecutionAttemptRecord.find_by(
            payment_refund_id: record.id,
            idempotency_key: idempotency_key
          )
          return replay_execution(record, existing, decision) if existing

          operation = "execution_#{decision.outcome}"
          next_status = Domain::Policies::RefundPolicy.transition(
            status: record.status,
            operation: operation
          )
          attempt = RefundExecutionAttemptRecord.create!(
            id: SecureRandom.uuid,
            payment_refund_id: record.id,
            payment_id: record.payment_id,
            attempt_sequence: record.execution_attempt_records.count + 1,
            outcome: decision.outcome,
            refund_method: record.refund_method,
            evidence_digest: decision.evidence_digest,
            external_reference_digest: decision.external_reference_digest,
            failure_code: decision.failure_code,
            idempotency_key: idempotency_key,
            **authority_attributes(authorization),
            transaction_id: RefundExecutionAttemptRecord.connection.select_value(
              "SELECT txid_current()"
            ),
            executed_at: now,
            created_at: now,
            updated_at: now
          )
          if next_status == "succeeded"
            payment_record = PaymentRecord.lock.find(record.payment_id)
            payment = payment_mapper.to_domain(payment_record)
            payment.record_refund(amount: record.amount, now: now)
            payment_mapper.apply(payment, payment_record).save!
          end
          record.update!(
            status: next_status,
            succeeded_at: next_status == "succeeded" ? now : nil,
            latest_failure_code: decision.failure_code,
            updated_at: now
          )
          Result.new(refund: snapshot(record.reload), replayed: false, audit_recorded: false)
        rescue ActiveRecord::RecordNotFound => error
          raise Application::Ports::RefundRepository::NotFound, cause: error
        rescue PG::Error => error
          raise mapped_database_error(error), cause: error
        end

        private

        attr_reader :payment_mapper

        def scoped_refund(id, organization_id, branch_id, order_id)
          RefundRecord.lock.find_by!(
            id: id,
            organization_id: organization_id,
            branch_id: branch_id,
            order_id: order_id
          )
        end

        def replay_request(record, payment:, amount:, refund_method:)
          unless record.payment_id == payment.id.to_s && record.amount == amount &&
              record.currency_code == payment.currency_code &&
              record.refund_method == refund_method
            raise Domain::Errors::RuleViolation.new(
              "idempotency_conflict", "Idempotency key was already used with different refund input"
            )
          end
          Result.new(refund: snapshot(record), replayed: true, audit_recorded: false)
        end

        def replay_execution(record, attempt, decision)
          unless attempt.outcome == decision.outcome &&
              attempt.evidence_digest == decision.evidence_digest &&
              attempt.external_reference_digest == decision.external_reference_digest &&
              attempt.failure_code == decision.failure_code
            raise Domain::Errors::RuleViolation.new(
              "idempotency_conflict", "Idempotency key was already used with different execution input"
            )
          end
          Result.new(refund: snapshot(record), replayed: true, audit_recorded: false)
        end

        def authority_attributes(authorization)
          {
            actor_id: authorization.actor_id,
            session_id: authorization.session_id,
            correlation_id: authorization.correlation_id,
            role_assignment_reference: authorization.role_assignment_reference,
            employee_reference: authorization.employee_reference,
            assurance_reference: authorization.assurance_reference,
            capability: authorization.capability,
            authority_kind: authorization.authority_kind.to_s
          }
        end

        def snapshot(record)
          Application::Ports::RefundRepository::Refund.new(
            id: record.id.to_s,
            organization_id: record.organization_id.to_s,
            branch_id: record.branch_id.to_s,
            order_id: record.order_id.to_s,
            payment_id: record.payment_id.to_s,
            amount: record.amount,
            currency_code: record.currency_code,
            refund_method: record.refund_method,
            status: record.status,
            requested_by_actor_id: record.requested_by_actor_id.to_s,
            requested_at: record.requested_at,
            approved_at: record.approved_at,
            succeeded_at: record.succeeded_at,
            latest_failure_code: record.latest_failure_code,
            execution_attempts: record.execution_attempt_records.map { |attempt| snapshot_attempt(attempt) }
          )
        end

        def snapshot_attempt(attempt)
          Application::Ports::RefundRepository::ExecutionAttempt.new(
            id: attempt.id.to_s,
            attempt_sequence: attempt.attempt_sequence,
            outcome: attempt.outcome,
            refund_method: attempt.refund_method,
            evidence_digest: attempt.evidence_digest,
            external_reference_digest: attempt.external_reference_digest,
            failure_code: attempt.failure_code,
            actor_id: attempt.actor_id.to_s,
            executed_at: attempt.executed_at
          )
        end

        def result_from_row(row)
          Result.new(
            refund: snapshot_from_row(row),
            replayed: ActiveModel::Type::Boolean.new.cast(row.fetch("replayed")),
            audit_recorded: true
          )
        end

        def snapshot_from_row(row)
          Application::Ports::RefundRepository::Refund.new(
            id: row.fetch("refund_id"),
            organization_id: row.fetch("organization_id"),
            branch_id: row.fetch("branch_id"),
            order_id: row.fetch("order_id"),
            payment_id: row.fetch("payment_id"),
            amount: Integer(row.fetch("amount")),
            currency_code: row.fetch("currency_code"),
            refund_method: row.fetch("refund_method"),
            status: row.fetch("refund_status"),
            requested_by_actor_id: row.fetch("requested_by_actor_id"),
            requested_at: parse_time(row.fetch("requested_at")),
            approved_at: row["approved_at"] && parse_time(row.fetch("approved_at")),
            succeeded_at: row["succeeded_at"] && parse_time(row.fetch("succeeded_at")),
            latest_failure_code: row["latest_failure_code"],
            execution_attempts: []
          )
        end

        def authority_parameters(session_secret, authorization)
          unless Application::Contracts::FinancialOperationAuthorization.trusted?(authorization) &&
              session_secret.is_a?(String) && !session_secret.empty?
            raise Domain::Errors::RuleViolation.new(
              "forbidden", "Financial operation authorization is invalid"
            )
          end
          [
            session_secret, authorization.actor_id, authorization.organization_id,
            authorization.branch_id, authorization.session_id, authorization.correlation_id,
            authorization.capability, authorization.authority_kind.to_s,
            authorization.role_assignment_reference, authorization.employee_reference,
            authorization.assurance_reference, authorization.authorized_at.iso8601(6)
          ]
        end

        def mapped_database_error(error)
          message = error.result&.error_field(PG::Result::PG_DIAG_MESSAGE_PRIMARY)
          code, public_message = case message
          when "Refund amount exceeds the unreserved refundable balance",
            "Refund amount exceeds the refundable balance"
            [ "refundable_amount_exceeded", "Refund amount exceeds the refundable balance" ]
          when "Refund request idempotency conflict", "Refund execution idempotency conflict"
            [ "idempotency_conflict", "Idempotency key was already used with different input" ]
          when "Payment is not refundable"
            [ "refund_not_available", "Payment is not refundable" ]
          when "Refund is not awaiting approval", "Refund cannot receive another execution result"
            [ "refund_transition_invalid", "Refund cannot transition from its current status" ]
          when "Refund execution evidence is invalid"
            [ "refund_execution_evidence_invalid", "Refund execution evidence is invalid" ]
          when "Refund approver and executor must be different actors"
            [
              "refund_executor_separation_required",
              "Refund approver and executor must be different actors"
            ]
          else
            [ "forbidden", "Refund operation was rejected by database authority" ]
          end
          Domain::Errors::RuleViolation.new(code, public_message)
        end

        def parse_time(value)
          value.respond_to?(:to_time) ? value.to_time.utc : Time.iso8601(value)
        end

        def guarded_runtime?
          ActiveModel::Type::Boolean.new.cast(RefundRecord.connection.select_value(<<~SQL))
            SELECT NOT (
              session_user = pg_get_userbyid(tables.relowner)
              OR pg_has_role(session_user, pg_get_userbyid(tables.relowner), 'MEMBER')
            )
            FROM pg_class AS tables
            WHERE tables.oid = 'public.payment_refunds'::regclass
          SQL
        end
      end
    end
  end
end
