require "digest"
require "securerandom"
require "time"

module Payments
  module Infrastructure
    module Persistence
      class ActiveRecordReconciliationRepository
        include Application::Ports::ReconciliationRepository

        REFERENCE_STATE_SQL = <<~SQL.freeze
          SELECT * FROM public.payment_reconciliation_reference_state(
            $1::varchar, $2::uuid, $3::uuid, $4::uuid, $5::uuid, $6::uuid,
            $7::varchar, $8::varchar, $9::uuid, $10::uuid, $11::uuid, $12::timestamptz,
            $13::uuid, $14::varchar
          )
        SQL
        RECORD_EVIDENCE_SQL = <<~SQL.freeze
          SELECT * FROM public.payment_record_reconciliation_evidence(
            $1::varchar, $2::uuid, $3::uuid, $4::uuid, $5::uuid, $6::uuid,
            $7::varchar, $8::varchar, $9::uuid, $10::uuid, $11::uuid, $12::timestamptz,
            $13::uuid, $14::uuid, $15::uuid, $16::varchar, $17::varchar, $18::bigint,
            $19::varchar, $20::varchar, $21::varchar, $22::varchar, $23::uuid,
            $24::timestamptz, $25::timestamptz
          )
        SQL
        BIND_BENEFICIARY_CONTEXT_SQL = <<~SQL.freeze
          SELECT * FROM public.payment_bind_reconciliation_beneficiary_context(
            $1::varchar, $2::uuid, $3::uuid, $4::uuid, $5::uuid, $6::uuid,
            $7::varchar, $8::varchar, $9::uuid, $10::uuid, $11::uuid, $12::timestamptz,
            $13::uuid, $14::integer, $15::varchar, $16::timestamptz
          )
        SQL
        APPROVE_SQL = <<~SQL.freeze
          SELECT * FROM public.payment_approve_reconciliation_case(
            $1::varchar, $2::uuid, $3::uuid, $4::uuid, $5::uuid, $6::uuid,
            $7::varchar, $8::varchar, $9::uuid, $10::uuid, $11::uuid, $12::timestamptz,
            $13::uuid, $14::uuid, $15::varchar, $16::timestamptz
          )
        SQL
        DECIDE_SQL = <<~SQL.freeze
          SELECT * FROM public.payment_decide_reconciliation_case(
            $1::varchar, $2::uuid, $3::uuid, $4::uuid, $5::uuid, $6::uuid,
            $7::varchar, $8::varchar, $9::uuid, $10::uuid, $11::uuid, $12::timestamptz,
            $13::uuid, $14::uuid, $15::varchar, $16::varchar, $17::varchar,
            $18::timestamptz
          )
        SQL

        def reference_state(
          organization_id:, payment_id:, external_reference_digest:, authorization: nil,
          session_secret: nil
        )
          if guarded_runtime?(ReconciliationEvidenceRecord.connection)
            row = ReconciliationEvidenceRecord.connection.raw_connection.exec_params(
              REFERENCE_STATE_SQL,
              authority_parameters(session_secret, authorization) +
                [ payment_id, external_reference_digest ]
            ).first
            return {
              duplicate: ActiveModel::Type::Boolean.new.cast(row.fetch("duplicate_reference")),
              conflicting: ActiveModel::Type::Boolean.new.cast(row.fetch("conflicting_reference"))
            }.freeze
          end

          matches = ReconciliationEvidenceRecord.where(
            organization_id: organization_id,
            external_reference_digest: external_reference_digest,
            source_type: "bank_observation"
          )
          {
            duplicate: matches.where.not(payment_id: payment_id).exists?,
            conflicting: matches.where(payment_id: payment_id).exists?
          }.freeze
        rescue PG::Error => error
          raise mapped_database_error(error), cause: error
        end

        def record_evidence(
          organization_id:, branch_id:, order_id:, payment_id:, source_type:, classification:,
          amount:, currency_code:, external_reference_digest:, evidence_digest:,
          idempotency_key:, actor_id:, observed_at:, now:, authorization: nil,
          session_secret: nil, beneficiary_configuration_version: nil,
          beneficiary_configuration_digest: nil, **
        )
          if guarded_runtime?(ReconciliationEvidenceRecord.connection)
            row = ReconciliationEvidenceRecord.connection.raw_connection.exec_params(
              RECORD_EVIDENCE_SQL,
              authority_parameters(session_secret, authorization) + [
                SecureRandom.uuid, SecureRandom.uuid, payment_id, source_type, classification,
                amount, currency_code, external_reference_digest, evidence_digest,
                idempotency_key, order_id, observed_at.iso8601(6), now.iso8601(6)
              ]
            ).first
            beneficiary_context = bind_beneficiary_context(
              evidence_id: row.fetch("evidence_id"), source_type: source_type,
              organization_id: organization_id, branch_id: branch_id,
              actor_id: actor_id, authorization: authorization, session_secret: session_secret,
              configuration_version: beneficiary_configuration_version,
              configuration_digest: beneficiary_configuration_digest, now: now,
              guarded: true
            )
            return Result.new(
              reconciliation_case: snapshot_from_row(row, beneficiary_context: beneficiary_context),
              replayed: ActiveModel::Type::Boolean.new.cast(row.fetch("replayed")),
              audit_recorded: true
            )
          end

          existing = ReconciliationEvidenceRecord.find_by(
            organization_id: organization_id,
            branch_id: branch_id,
            idempotency_key: idempotency_key
          )
          return replay(
            existing, source_type:, amount:, currency_code:, evidence_digest:,
            organization_id:, branch_id:, actor_id:, authorization:, session_secret:,
            beneficiary_configuration_version:, beneficiary_configuration_digest:, now:
          ) if existing

          evidence = ReconciliationEvidenceRecord.create!(
            organization_id: organization_id,
            branch_id: branch_id,
            order_id: order_id,
            payment_id: payment_id,
            source_type: source_type,
            classification: classification,
            amount: amount,
            currency_code: currency_code,
            external_reference_digest: external_reference_digest,
            evidence_digest: evidence_digest,
            idempotency_key: idempotency_key,
            recorded_by_actor_id: actor_id,
            observed_at: observed_at,
            created_at: now,
            updated_at: now
          )
          record = ReconciliationCaseRecord.create!(
            organization_id: organization_id,
            branch_id: branch_id,
            order_id: order_id,
            payment_id: payment_id,
            evidence_id: evidence.id,
            classification: classification,
            status: "open",
            opened_by_actor_id: actor_id,
            opened_at: now,
            created_at: now,
            updated_at: now
          )
          bind_beneficiary_context(
            evidence_id: evidence.id, source_type: source_type,
            organization_id: organization_id, branch_id: branch_id, actor_id: actor_id,
            authorization: authorization, session_secret: session_secret,
            configuration_version: beneficiary_configuration_version,
            configuration_digest: beneficiary_configuration_digest, now: now,
            guarded: false
          )
          Result.new(reconciliation_case: snapshot(record), replayed: false, audit_recorded: false)
        rescue ActiveRecord::RecordNotUnique
          existing = ReconciliationEvidenceRecord.find_by!(
            organization_id: organization_id,
            branch_id: branch_id,
            idempotency_key: idempotency_key
          )
          replay(
            existing, source_type:, amount:, currency_code:, evidence_digest:,
            organization_id:, branch_id:, actor_id:, authorization:, session_secret:,
            beneficiary_configuration_version:, beneficiary_configuration_digest:, now:
          )
        rescue ActiveRecord::RecordNotFound => error
          raise Application::Ports::ReconciliationRepository::NotFound, cause: error
        rescue PG::Error => error
          raise mapped_database_error(error), cause: error
        end

        def approve(
          case_id:, organization_id:, branch_id:, order_id:, authorization:, idempotency_key:,
          now:, transaction: nil, session_secret: nil, **
        )
          if guarded_runtime?(ReconciliationCaseRecord.connection)
            row = ReconciliationCaseRecord.connection.raw_connection.exec_params(
              APPROVE_SQL,
              authority_parameters(session_secret, authorization) +
                [ case_id, order_id, idempotency_key, now.iso8601(6) ]
            ).first
            return Result.new(
              reconciliation_case: snapshot_from_row(row),
              replayed: ActiveModel::Type::Boolean.new.cast(row.fetch("replayed")),
              audit_recorded: true
            )
          end

          record = ReconciliationCaseRecord.lock.find_by!(
            id: case_id,
            organization_id: organization_id,
            branch_id: branch_id,
            order_id: order_id
          )
          evidence = record.evidence_record
          unless Domain::Policies::ReconciliationPolicy.settlement_eligible?(
            source_type: evidence.source_type,
            classification: record.classification
          )
            raise Domain::Errors::RuleViolation.new(
              "unverified_payment_evidence",
              "Only exact, unique bank-origin evidence may settle a Payment"
            )
          end
          if ReconciliationEvidenceRecord.where(
            organization_id: organization_id,
            external_reference_digest: evidence.external_reference_digest,
            source_type: "bank_observation"
          ).where.not(id: evidence.id).exists?
            raise Domain::Errors::RuleViolation.new(
              "duplicate_payment_evidence",
              "Duplicate bank evidence cannot settle a Payment"
            )
          end
          if evidence.recorded_by_actor_id == authorization.actor_id
            raise Domain::Errors::RuleViolation.new(
              "reconciliation_reviewer_separation_required",
              "Bank observer and reconciliation reviewer must be different actors"
            )
          end

          existing = ReconciliationDecisionRecord.find_by(
            payment_reconciliation_case_id: record.id,
            idempotency_key: idempotency_key
          )
          return Result.new(
            reconciliation_case: snapshot(record), replayed: true, audit_recorded: false
          ) if existing
          unless record.status == "open"
            raise Domain::Errors::RuleViolation.new(
              "reconciliation_case_not_open", "Reconciliation Case is not open"
            )
          end

          ReconciliationDecisionRecord.create!(
            payment_reconciliation_case_id: record.id,
            payment_id: record.payment_id,
            evidence_id: evidence.id,
            decision_sequence: ReconciliationDecisionRecord.where(
              payment_reconciliation_case_id: record.id
            ).count + 1,
            decision: "approved",
            reason_digest: Digest::SHA256.hexdigest("exact-bank-evidence-approved"),
            idempotency_key: idempotency_key,
            actor_id: authorization.actor_id,
            session_id: authorization.session_id,
            correlation_id: authorization.correlation_id,
            role_assignment_reference: authorization.role_assignment_reference,
            employee_reference: authorization.employee_reference,
            assurance_reference: authorization.assurance_reference,
            capability: authorization.capability,
            authority_kind: authorization.authority_kind.to_s,
            transaction_id: ReconciliationDecisionRecord.connection.select_value("SELECT txid_current()"),
            decided_at: now,
            created_at: now,
            updated_at: now
          )
          record.update!(status: "approved", resolved_at: now, updated_at: now)
          Result.new(reconciliation_case: snapshot(record), replayed: false, audit_recorded: false)
        rescue ActiveRecord::RecordNotFound => error
          raise Application::Ports::ReconciliationRepository::NotFound, cause: error
        rescue PG::Error => error
          raise mapped_database_error(error), cause: error
        end

        def decide(
          decision:, reason_digest:, case_id:, organization_id:, branch_id:, order_id:,
          authorization:, idempotency_key:, now:, transaction: nil, session_secret: nil, **
        )
          if guarded_runtime?(ReconciliationCaseRecord.connection)
            row = ReconciliationCaseRecord.connection.raw_connection.exec_params(
              DECIDE_SQL,
              authority_parameters(session_secret, authorization) + [
                case_id, order_id, decision, reason_digest, idempotency_key, now.iso8601(6)
              ]
            ).first
            return Result.new(
              reconciliation_case: snapshot_from_row(row),
              replayed: ActiveModel::Type::Boolean.new.cast(row.fetch("replayed")),
              audit_recorded: true
            )
          end

          record = ReconciliationCaseRecord.lock.find_by!(
            id: case_id,
            organization_id: organization_id,
            branch_id: branch_id,
            order_id: order_id
          )
          evidence = record.evidence_record
          existing = ReconciliationDecisionRecord.find_by(
            payment_reconciliation_case_id: record.id,
            idempotency_key: idempotency_key
          )
          if existing
            unless existing.decision == decision && existing.reason_digest == reason_digest &&
                existing.actor_id == authorization.actor_id
              raise Domain::Errors::RuleViolation.new(
                "idempotency_conflict", "Idempotency key was already used with a different decision"
              )
            end
            return Result.new(
              reconciliation_case: snapshot(record), replayed: true, audit_recorded: false
            )
          end

          expected_status, next_status = decision == "rejected" ?
            [ "open", "rejected" ] : [ "rejected", "open" ]
          unless record.status == expected_status
            raise Domain::Errors::RuleViolation.new(
              "reconciliation_transition_invalid",
              "Reconciliation Case cannot transition from its current status"
            )
          end

          ReconciliationDecisionRecord.create!(
            payment_reconciliation_case_id: record.id,
            payment_id: record.payment_id,
            evidence_id: evidence.id,
            decision_sequence: ReconciliationDecisionRecord.where(
              payment_reconciliation_case_id: record.id
            ).count + 1,
            decision: decision,
            reason_digest: reason_digest,
            idempotency_key: idempotency_key,
            actor_id: authorization.actor_id,
            session_id: authorization.session_id,
            correlation_id: authorization.correlation_id,
            role_assignment_reference: authorization.role_assignment_reference,
            employee_reference: authorization.employee_reference,
            assurance_reference: authorization.assurance_reference,
            capability: authorization.capability,
            authority_kind: authorization.authority_kind.to_s,
            transaction_id: ReconciliationDecisionRecord.connection.select_value("SELECT txid_current()"),
            decided_at: now,
            created_at: now,
            updated_at: now
          )
          record.update!(
            status: next_status,
            resolved_at: next_status == "rejected" ? now : nil,
            updated_at: now
          )
          Result.new(reconciliation_case: snapshot(record), replayed: false, audit_recorded: false)
        rescue ActiveRecord::RecordNotFound => error
          raise Application::Ports::ReconciliationRepository::NotFound, cause: error
        rescue PG::Error => error
          raise mapped_database_error(error), cause: error
        end

        private

        def replay(
          existing, source_type:, amount:, currency_code:, evidence_digest:,
          organization_id:, branch_id:, actor_id:, authorization:, session_secret:,
          beneficiary_configuration_version:, beneficiary_configuration_digest:, now:
        )
          unless existing.source_type == source_type && existing.amount == amount &&
              existing.currency_code == currency_code && existing.evidence_digest == evidence_digest
            raise Domain::Errors::RuleViolation.new(
              "idempotency_conflict", "Idempotency key was already used with different evidence"
            )
          end

          bind_beneficiary_context(
            evidence_id: existing.id, source_type: source_type,
            organization_id: organization_id, branch_id: branch_id, actor_id: actor_id,
            authorization: authorization, session_secret: session_secret,
            configuration_version: beneficiary_configuration_version,
            configuration_digest: beneficiary_configuration_digest, now: now,
            guarded: false
          )
          record = ReconciliationCaseRecord.find_by!(evidence_id: existing.id)
          Result.new(reconciliation_case: snapshot(record), replayed: true, audit_recorded: false)
        end

        def bind_beneficiary_context(
          evidence_id:, source_type:, organization_id:, branch_id:, actor_id:, authorization:,
          session_secret:, configuration_version:, configuration_digest:, now:, guarded:
        )
          return nil unless source_type == "bank_observation"
          unless configuration_version.is_a?(Integer) && configuration_version.positive? &&
              configuration_digest.to_s.match?(/\A[0-9a-f]{64}\z/)
            raise Domain::Errors::RuleViolation.new(
              "bank_transfer_configuration_invalid", "Bank beneficiary context is invalid"
            )
          end

          if guarded
            row = ReconciliationEvidenceRecord.connection.raw_connection.exec_params(
              BIND_BENEFICIARY_CONTEXT_SQL,
              authority_parameters(session_secret, authorization) + [
                evidence_id, configuration_version, configuration_digest, now.iso8601(6)
              ]
            ).first
            return {
              version: Integer(row.fetch("configuration_version")),
              digest: row.fetch("configuration_digest")
            }.freeze
          end

          existing = ReconciliationBeneficiaryContextRecord.find_by(
            payment_reconciliation_evidence_id: evidence_id
          )
          if existing
            unless existing.organization_id.to_s == organization_id.to_s &&
                existing.branch_id.to_s == branch_id.to_s &&
                existing.recorded_by_actor_id.to_s == actor_id.to_s &&
                existing.configuration_version == configuration_version &&
                existing.configuration_digest == configuration_digest
              raise Domain::Errors::RuleViolation.new(
                "idempotency_conflict", "Evidence is already bound to another beneficiary context"
              )
            end
            return { version: existing.configuration_version, digest: existing.configuration_digest }.freeze
          end

          context = ReconciliationBeneficiaryContextRecord.create!(
            payment_reconciliation_evidence_id: evidence_id,
            organization_id: organization_id,
            branch_id: branch_id,
            recorded_by_actor_id: actor_id,
            configuration_version: configuration_version,
            configuration_digest: configuration_digest,
            created_at: now
          )
          { version: context.configuration_version, digest: context.configuration_digest }.freeze
        end

        def snapshot(record)
          evidence = record.evidence_record
          beneficiary_context = ReconciliationBeneficiaryContextRecord.find_by(
            payment_reconciliation_evidence_id: evidence.id
          )
          Application::Ports::ReconciliationRepository::Case.new(
            id: record.id.to_s,
            organization_id: record.organization_id.to_s,
            branch_id: record.branch_id.to_s,
            order_id: record.order_id.to_s,
            payment_id: record.payment_id.to_s,
            evidence: Application::Ports::ReconciliationRepository::Evidence.new(
              id: evidence.id.to_s,
              organization_id: evidence.organization_id.to_s,
              branch_id: evidence.branch_id.to_s,
              order_id: evidence.order_id.to_s,
              payment_id: evidence.payment_id.to_s,
              source_type: evidence.source_type,
              classification: evidence.classification,
              amount: evidence.amount,
              currency_code: evidence.currency_code,
              external_reference_digest: evidence.external_reference_digest,
              evidence_digest: evidence.evidence_digest,
              recorded_by_actor_id: evidence.recorded_by_actor_id.to_s,
              observed_at: evidence.observed_at,
              beneficiary_configuration_version: beneficiary_context&.configuration_version,
              beneficiary_configuration_digest: beneficiary_context&.configuration_digest
            ),
            classification: record.classification,
            status: record.status,
            opened_by_actor_id: record.opened_by_actor_id.to_s,
            opened_at: record.opened_at,
            resolved_at: record.resolved_at
          )
        end

        def snapshot_from_row(row, beneficiary_context: nil)
          evidence = Application::Ports::ReconciliationRepository::Evidence.new(
            id: row.fetch("evidence_id"),
            organization_id: row.fetch("organization_id"),
            branch_id: row.fetch("branch_id"),
            order_id: row.fetch("order_id"),
            payment_id: row.fetch("payment_id"),
            source_type: row.fetch("source_type"),
            classification: row.fetch("classification"),
            amount: Integer(row.fetch("amount")),
            currency_code: row.fetch("currency_code"),
            external_reference_digest: row.fetch("external_reference_digest"),
            evidence_digest: row.fetch("evidence_digest"),
            recorded_by_actor_id: row.fetch("recorded_by_actor_id"),
            observed_at: parse_time(row.fetch("observed_at")),
            beneficiary_configuration_version: beneficiary_context&.fetch(:version),
            beneficiary_configuration_digest: beneficiary_context&.fetch(:digest)
          )
          Application::Ports::ReconciliationRepository::Case.new(
            id: row.fetch("case_id"),
            organization_id: row.fetch("organization_id"),
            branch_id: row.fetch("branch_id"),
            order_id: row.fetch("order_id"),
            payment_id: row.fetch("payment_id"),
            evidence: evidence,
            classification: row.fetch("classification"),
            status: row.fetch("case_status"),
            opened_by_actor_id: row.fetch("opened_by_actor_id"),
            opened_at: parse_time(row.fetch("opened_at")),
            resolved_at: row["resolved_at"] && parse_time(row.fetch("resolved_at"))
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

        def parse_time(value)
          value.respond_to?(:to_time) ? value.to_time.utc : Time.iso8601(value)
        end

        def mapped_database_error(error)
          message = error.result&.error_field(PG::Result::PG_DIAG_MESSAGE_PRIMARY)
          code, public_message = case message
          when "Payment reconciliation scope is invalid",
            "One exact Payment reconciliation scope is required",
            "One exact Reconciliation Case is required"
            [ "resource_not_found", "Payment reconciliation target was not found" ]
          when "Payment evidence idempotency conflict",
            "Reconciliation decision idempotency conflict"
            [ "idempotency_conflict", "Idempotency key was already used with different input" ]
          when "Payment evidence classification is invalid"
            [ "invalid_payment_evidence", "Payment evidence is invalid" ]
          when "Only exact unique bank evidence may settle a Payment"
            [ "unverified_payment_evidence", "Payment evidence is not settlement eligible" ]
          when "Bank observer and reconciliation reviewer must be different actors"
            [
              "reconciliation_reviewer_separation_required",
              "Bank observer and reconciliation reviewer must be different actors"
            ]
          when "Bank beneficiary context is invalid"
            [ "bank_transfer_configuration_invalid", "Bank beneficiary context is invalid" ]
          when "Bank beneficiary context conflict"
            [ "idempotency_conflict", "Evidence is already bound to another beneficiary context" ]
          when "Reconciliation Case transition is invalid"
            [ "reconciliation_transition_invalid", "Reconciliation Case cannot transition" ]
          when "Reconciliation rejection reason is invalid",
            "Reconciliation reopening reason is invalid",
            "Reconciliation decision is invalid"
            [ "invalid_reconciliation_decision", "Reconciliation decision is invalid" ]
          else
            [ "forbidden", "Payment reconciliation was rejected by database authority" ]
          end
          Domain::Errors::RuleViolation.new(code, public_message)
        end

        def guarded_runtime?(connection)
          ActiveModel::Type::Boolean.new.cast(connection.select_value(<<~SQL))
            SELECT NOT (
              session_user = pg_get_userbyid(tables.relowner)
              OR pg_has_role(session_user, pg_get_userbyid(tables.relowner), 'MEMBER')
            )
            FROM pg_class AS tables
            WHERE tables.oid = 'public.payment_reconciliation_cases'::regclass
          SQL
        end
      end
    end
  end
end
