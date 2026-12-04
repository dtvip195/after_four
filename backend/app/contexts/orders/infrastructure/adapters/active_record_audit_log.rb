module Orders
  module Infrastructure
    module Adapters
      class ActiveRecordAuditLog
        def order_created(order:, now:, transaction: nil, authorization: nil, actor_id: nil)
          append(
            order: order,
            actor_type: "user",
            actor_id: authorization&.actor_id || actor_id,
            event_type: "order.created",
            idempotency_key: "order.created:#{order.creation_idempotency_key}",
            metadata: { channel: order.channel.to_s },
            now: now
          )
        end

        def order_confirmed(transaction:, order:, authorization:, before_state:, now:)
          append(
            order: order,
            actor_type: "user",
            actor_id: authorization.actor_id,
            event_type: "order.confirmed",
            idempotency_key: "order.confirmed:#{order.confirmation_idempotency_key}",
            metadata: { payment_expires_at: order.payment_expires_at.iso8601 },
            now: now
          )
        end

        def order_item_added(transaction:, order:, item:, authorization:, idempotency_key:, now:)
          append(
            order: order,
            actor_type: "user",
            actor_id: authorization.actor_id,
            event_type: "order.item_added",
            idempotency_key: "order.item_added:#{idempotency_key}",
            metadata: {
              item_id: item.id,
              variant_id: item.terms.variant_id,
              price_version_id: item.terms.price_version_id,
              quantity: item.quantity,
              unit_price_amount: item.terms.unit_price_amount,
              line_total_amount: item.line_total_amount,
              currency_code: item.terms.currency_code,
              order_version: order.lock_version
            },
            now: now
          )
        end

        def order_item_quantity_changed(
          transaction:, order:, item:, authorization:, idempotency_key:, before_state:, now:
        )
          append(
            order: order,
            actor_type: "user",
            actor_id: authorization.actor_id,
            event_type: "order.item_quantity_changed",
            idempotency_key: "order.item_quantity_changed:#{idempotency_key}",
            metadata: item_metadata(order, item),
            now: now
          )
        end

        def order_item_removed(transaction:, order:, item:, authorization:, idempotency_key:, now:)
          append(
            order: order,
            actor_type: "user",
            actor_id: authorization.actor_id,
            event_type: "order.item_removed",
            idempotency_key: "order.item_removed:#{idempotency_key}",
            metadata: item_metadata(order, item),
            now: now
          )
        end

        def order_draft_repriced(transaction:, order:, acceptances:, authorization:, idempotency_key:, now:)
          append(
            order: order,
            actor_type: "user",
            actor_id: authorization.actor_id,
            event_type: "order.draft_repriced",
            idempotency_key: "order.draft_repriced:#{idempotency_key}",
            metadata: {
              changed_item_ids: acceptances.map(&:order_item_id),
              total_amount: order.total.amount,
              currency_code: order.total.currency_code,
              order_version: order.lock_version
            },
            now: now
          )
        end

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

        def item_metadata(order, item)
          {
            item_id: item.id,
            variant_id: item.terms.variant_id,
            price_version_id: item.terms.price_version_id,
            quantity: item.quantity,
            unit_price_amount: item.terms.unit_price_amount,
            line_total_amount: item.line_total_amount,
            currency_code: item.terms.currency_code,
            order_version: order.lock_version
          }
        end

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
