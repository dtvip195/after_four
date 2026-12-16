module Orders
  module Infrastructure
    module Adapters
      class ActiveRecordBranchAuditLog
        def order_held(order:, actor_id:, reason:, now:)
          append(
            order: order,
            actor_type: "user",
            actor_id: actor_id,
            event_type: "order.held",
            idempotency_key: "order.held:#{order.hold_idempotency_key}",
            metadata: { reason: reason },
            now: now
          )
        end

        def order_expired(order:, now:)
          append(
            order: order,
            actor_type: "system",
            event_type: "order.payment_window_expired",
            idempotency_key: "order.payment_window_expired:#{order.id}",
            metadata: {},
            now: now
          )
        end

        private

        def append(order:, actor_type:, event_type:, idempotency_key:, metadata:, now:, actor_id: nil)
          AuditEvent.create!(
            branch_id: order.branch_id,
            actor_type: actor_type,
            actor_id: actor_id,
            event_type: event_type,
            subject_type: "Order",
            subject_id: order.id.to_s,
            idempotency_key: idempotency_key,
            metadata: metadata,
            occurred_at: now,
            created_at: now
          )
        end
      end
    end
  end
end
