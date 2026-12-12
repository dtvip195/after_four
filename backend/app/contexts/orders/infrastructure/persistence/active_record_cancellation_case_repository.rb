module Orders
  module Infrastructure
    module Persistence
      class ActiveRecordCancellationCaseRepository
        include Application::Ports::CancellationCaseRepository

        def lock_order(organization_id:, branch_id:, order_id:)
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

        def find(organization_id:, branch_id:, order_id:)
          record = OrderCancellationCaseRecord.find_by(
            organization_id: organization_id, branch_id: branch_id, order_id: order_id
          )
          record && snapshot(record)
        end

        def request(
          order:, financial:, preparation:, reason:, authorization:, idempotency_key:,
          owner_required:, now:
        )
          existing = OrderCancellationCaseRecord.find_by(
            branch_id: authorization.branch_id,
            request_idempotency_key: idempotency_key
          )
          return replay_request!(existing, order:, reason:, authorization:) if existing
          status = owner_required || financial.state == "unknown" ? "awaiting_owner" : "executed"
          cancel_order!(order.fetch(:id), now) if status == "executed"
          record = OrderCancellationCaseRecord.create!(
            id: SecureRandom.uuid,
            organization_id: authorization.organization_id,
            branch_id: authorization.branch_id,
            order_id: order.fetch(:id),
            status: status,
            order_status_snapshot: order.fetch(:status),
            payment_state_snapshot: financial.state,
            preparation_state_snapshot: preparation.state,
            refund_required_amount: financial.refundable_amount,
            currency_code: financial.currency_code,
            reason: reason,
            requested_by_actor_id: authorization.actor_id,
            executed_by_actor_id: status == "executed" ? authorization.actor_id : nil,
            request_idempotency_key: idempotency_key,
            requested_at: now,
            executed_at: status == "executed" ? now : nil,
            created_at: now,
            updated_at: now
          )
          append_event!(record:, authorization:, event_type: "cancellation_requested", idempotency_key:, now:)
          if status == "executed"
            append_event!(record:, authorization:, event_type: "cancellation_executed", idempotency_key:, now:)
          end
          snapshot(record)
        rescue ActiveRecord::RecordNotUnique
          record = OrderCancellationCaseRecord.find_by!(
            branch_id: authorization.branch_id, request_idempotency_key: idempotency_key
          )
          replay_request!(record, order:, reason:, authorization:)
        end

        def approve(case_id:, financial:, preparation:, authorization:, idempotency_key:, now:)
          record = scoped_lock!(case_id, authorization)
          if record.status != "awaiting_owner"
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
          cancel_order!(record.order_id, now)
          record.update!(
            status: "executed",
            payment_state_snapshot: financial.state,
            preparation_state_snapshot: preparation.state,
            refund_required_amount: financial.refundable_amount,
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

        def replay_request!(record, order:, reason:, authorization:)
          unless record.organization_id.to_s == authorization.organization_id.to_s &&
              record.order_id.to_s == order.fetch(:id).to_s &&
              record.requested_by_actor_id.to_s == authorization.actor_id.to_s &&
              record.reason == reason
            raise Domain::Errors::RuleViolation.new(
              "idempotency_conflict", "Cancellation key was used with different input"
            )
          end
          snapshot(record)
        end

        def cancel_order!(order_id, now)
          order = OrderRecord.lock.find(order_id)
          return if %w[cancelled closed].include?(order.status)

          order.update!(status: "cancelled", updated_at: now)
        end

        def scoped_lock!(case_id, authorization)
          OrderCancellationCaseRecord.lock.find_by!(
            id: case_id,
            organization_id: authorization.organization_id,
            branch_id: authorization.branch_id
          )
        rescue ActiveRecord::RecordNotFound
          raise Domain::Errors::RuleViolation.new("resource_not_found", "Cancellation case was not found")
        end

        def append_event!(record:, authorization:, event_type:, idempotency_key:, now:)
          OrderOperationalCaseEventRecord.create!(
            id: SecureRandom.uuid,
            organization_id: record.organization_id,
            branch_id: record.branch_id,
            order_cancellation_case_id: record.id,
            event_type: event_type,
            actor_id: authorization.actor_id,
            idempotency_key: idempotency_key,
            metadata: {
              order_id: record.order_id,
              capability: authorization.capability,
              correlation_id: authorization.correlation_id
            },
            occurred_at: now,
            created_at: now
          )
        end

        def snapshot(record)
          {
            id: record.id.to_s,
            organization_id: record.organization_id.to_s,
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
