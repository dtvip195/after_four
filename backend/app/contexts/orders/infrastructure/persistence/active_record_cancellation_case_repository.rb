module Orders
  module Infrastructure
    module Persistence
      class ActiveRecordCancellationCaseRepository
        include Application::Ports::CancellationCaseRepository

        def lock_order(brand_id:, branch_id:, order_id:)
          order = OrderRecord.lock.find_by!(id: order_id, branch_id: branch_id)
          {
            id: order.id.to_s,
            branch_id: order.branch_id.to_s,
            status: order.status,
            total_amount: order.total_amount,
            currency_code: order.currency_code
          }.freeze
        rescue ActiveRecord::RecordNotFound
          raise Domain::Errors::RuleViolation.new("resource_not_found", "Order was not found")
        end

        def find(brand_id:, branch_id:, order_id:)
          record = OrderCancellationCaseRecord.find_by(
            brand_id: brand_id, branch_id: branch_id, order_id: order_id
          )
          record && snapshot(record)
        end

        def replay_request(brand_id:, branch_id:, order_id:, reason:, actor_id:, idempotency_key:)
          record = OrderCancellationCaseRecord.find_by(
            branch_id:,
            request_idempotency_key: idempotency_key
          )
          return unless record

          replay_request!(
            record,
            order_id:,
            reason:,
            brand_id:,
            actor_id:
          )
        end

        def request(
          order:, financial:, preparation:, reason:, authorization:, idempotency_key:,
          approval_required:, now:
        )
          existing = OrderCancellationCaseRecord.find_by(
            branch_id: authorization.branch_id,
            request_idempotency_key: idempotency_key
          )
          if existing
            return replay_request!(
              existing,
              order_id: order.fetch(:id),
              reason:,
              brand_id: authorization.brand_id,
              actor_id: authorization.actor_id
            )
          end
          validate_direct_cancellation_evidence!(
            order:,
            financial:,
            preparation:,
            approval_required:
          )
          cancel_order!(
            order.fetch(:id),
            now,
            expected_status: order.fetch(:status),
            expected_total_amount: order.fetch(:total_amount)
          )
          record = OrderCancellationCaseRecord.create!(
            id: SecureRandom.uuid,
            brand_id: authorization.brand_id,
            branch_id: authorization.branch_id,
            order_id: order.fetch(:id),
            status: "executed",
            order_status_snapshot: order.fetch(:status),
            payment_state_snapshot: financial.state,
            preparation_state_snapshot: preparation.state,
            refund_required_amount: financial.refundable_amount,
            currency_code: financial.currency_code,
            reason: reason,
            requested_by_actor_id: authorization.actor_id,
            executed_by_actor_id: authorization.actor_id,
            request_idempotency_key: idempotency_key,
            requested_at: now,
            executed_at: now,
            created_at: now,
            updated_at: now
          )
          append_event!(record:, authorization:, event_type: "cancellation_requested", idempotency_key:, now:)
          append_event!(record:, authorization:, event_type: "cancellation_executed", idempotency_key:, now:)
          snapshot(record)
        rescue ActiveRecord::RecordNotUnique
          record = OrderCancellationCaseRecord.find_by!(
            branch_id: authorization.branch_id, request_idempotency_key: idempotency_key
          )
          replay_request!(
            record,
            order_id: order.fetch(:id),
            reason:,
            brand_id: authorization.brand_id,
            actor_id: authorization.actor_id
          )
        end

        def approve(case_id:, financial:, preparation:, authorization:, idempotency_key:, now:)
          record = scoped_lock!(case_id, authorization)
          if record.status != "awaiting_approval"
            if record.approval_idempotency_key == idempotency_key &&
                record.approved_by_actor_id.to_s == authorization.actor_id.to_s
              return snapshot(record)
            end
            raise Domain::Errors::RuleViolation.new("cancellation_approval_not_allowed", "Cancellation cannot be approved")
          end
          if financial.state == "unknown"
            raise Domain::Errors::RuleViolation.new(
              "financial_outcome_unknown", "Unknown Payment outcome blocks cancellation approval"
            )
          end
          unless financial.state == "unpaid" && preparation.state == "none" &&
              record.payment_state_snapshot == "unpaid" &&
              record.preparation_state_snapshot == "none" &&
              record.refund_required_amount.zero?
            raise Domain::Errors::RuleViolation.new(
              "cancellation_approval_not_allowed",
              "Retained cancellation evidence is not eligible for direct cancellation"
            )
          end
          cancel_order!(
            record.order_id,
            now,
            expected_status: record.order_status_snapshot,
            expected_total_amount: OrderRecord.where(id: record.order_id).pick(:total_amount)
          )
          record.update!(
            status: "executed",
            approved_by_actor_id: authorization.actor_id,
            executed_by_actor_id: authorization.actor_id,
            approval_idempotency_key: idempotency_key,
            approved_at: now,
            executed_at: now,
            updated_at: now
          )
          append_event!(record:, authorization:, event_type: "cancellation_approved", idempotency_key:, now:)
          append_event!(record:, authorization:, event_type: "cancellation_executed", idempotency_key:, now:)
          snapshot(record)
        end

        def close(case_id:, blockers:, authorization:, idempotency_key:, now:)
          record = scoped_lock!(case_id, authorization)
          if record.status == "closed"
            if record.closure_idempotency_key == idempotency_key &&
                record.closed_by_actor_id.to_s == authorization.actor_id.to_s
              return snapshot(record)
            end
            raise Domain::Errors::RuleViolation.new("idempotency_conflict", "Case was already closed")
          end
          unless record.status == "executed"
            raise Domain::Errors::RuleViolation.new("cancellation_not_executed", "Cancellation is not executed")
          end
          unless blockers.empty?
            raise Domain::Errors::RuleViolation.new(
              "operational_case_blocked", "Operational case still has unresolved outcomes",
              details: { blockers: blockers }
            )
          end
          record.update!(
            status: "closed",
            closed_by_actor_id: authorization.actor_id,
            closure_idempotency_key: idempotency_key,
            closed_at: now,
            updated_at: now
          )
          append_event!(record:, authorization:, event_type: "case_closed", idempotency_key:, now:)
          snapshot(record)
        end

        private

        def replay_request!(record, order_id:, reason:, brand_id:, actor_id:)
          unless record.brand_id.to_s == brand_id.to_s &&
              record.order_id.to_s == order_id.to_s &&
              record.requested_by_actor_id.to_s == actor_id.to_s &&
              record.reason == reason
            raise Domain::Errors::RuleViolation.new(
              "idempotency_conflict", "Cancellation key was used with different input"
            )
          end
          snapshot(record)
        end

        def cancel_order!(order_id, now, expected_status:, expected_total_amount:)
          order = OrderRecord.lock.find(order_id)
          unless order.status == expected_status &&
              Domain::Policies::CancellationEligibilityPolicy::CANCELLABLE_ORDER_STATUSES.include?(order.status) &&
              (order.status != "draft" || expected_total_amount.to_i.positive?)
            raise Domain::Errors::RuleViolation.new(
              "order_not_cancellable",
              "Order state changed before cancellation could be persisted"
            )
          end

          order.update!(status: "cancelled", updated_at: now)
        end

        def validate_direct_cancellation_evidence!(order:, financial:, preparation:, approval_required:)
          valid = approval_required == false &&
            Domain::Policies::CancellationEligibilityPolicy::CANCELLABLE_ORDER_STATUSES.include?(
              order.fetch(:status)
            ) &&
            (order.fetch(:status) != "draft" || order.fetch(:total_amount).to_i.positive?) &&
            financial.state == "unpaid" && financial.refundable_amount.zero? &&
            preparation.state == "none"
          return if valid

          raise Domain::Errors::RuleViolation.new(
            "order_not_cancellable",
            "Cancellation persistence rejected unsafe lifecycle evidence"
          )
        end

        def scoped_lock!(case_id, authorization)
          OrderCancellationCaseRecord.lock.find_by!(
            id: case_id,
            brand_id: authorization.brand_id,
            branch_id: authorization.branch_id
          )
        rescue ActiveRecord::RecordNotFound
          raise Domain::Errors::RuleViolation.new("resource_not_found", "Cancellation case was not found")
        end

        def append_event!(record:, authorization:, event_type:, idempotency_key:, now:)
          OrderOperationalCaseEventRecord.create!(
            id: SecureRandom.uuid,
            brand_id: record.brand_id,
            branch_id: record.branch_id,
            order_cancellation_case_id: record.id,
            event_type: event_type,
            actor_id: authorization.actor_id,
            idempotency_key: idempotency_key,
            metadata: {
              order_id: record.order_id,
              operation: authorization.operation,
              capability: authorization.capability,
              correlation_id: authorization.correlation_id,
              authority_kind: authorization.authority_kind,
              membership_reference: authorization.membership_reference,
              employee_reference: authorization.employee_reference || "none",
              assurance_reference: authorization.assurance_reference
            },
            occurred_at: now,
            created_at: now
          )
        end

        def snapshot(record)
          {
            id: record.id.to_s,
            brand_id: record.brand_id.to_s,
            branch_id: record.branch_id.to_s,
            order_id: record.order_id.to_s,
            status: record.status,
            order_status_snapshot: record.order_status_snapshot,
            payment_state_snapshot: record.payment_state_snapshot,
            preparation_state_snapshot: record.preparation_state_snapshot,
            refund_required_amount: record.refund_required_amount,
            currency_code: record.currency_code,
            reason: record.reason,
            requested_by_actor_id: record.requested_by_actor_id.to_s,
            approved_by_actor_id: record.approved_by_actor_id&.to_s,
            executed_by_actor_id: record.executed_by_actor_id&.to_s,
            closed_by_actor_id: record.closed_by_actor_id&.to_s,
            requested_at: record.requested_at,
            approved_at: record.approved_at,
            executed_at: record.executed_at,
            closed_at: record.closed_at
          }.freeze
        end
      end
    end
  end
end
