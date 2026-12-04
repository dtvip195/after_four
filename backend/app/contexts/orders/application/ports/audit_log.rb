module Orders
  module Application
    module Ports
      module AuditLog
        def order_created(transaction:, order:, authorization:, now:)
          raise NotImplementedError
        end

        def order_confirmed(transaction:, order:, authorization:, before_state:, now:)
          raise NotImplementedError
        end

        def order_item_added(transaction:, order:, item:, authorization:, idempotency_key:, now:)
          raise NotImplementedError
        end

        def order_item_quantity_changed(
          transaction:, order:, item:, authorization:, idempotency_key:, before_state:, now:
        )
          raise NotImplementedError
        end

        def order_item_removed(transaction:, order:, item:, authorization:, idempotency_key:, now:)
          raise NotImplementedError
        end

        def order_draft_repriced(
          transaction:, order:, acceptances:, authorization:, idempotency_key:, now:
        )
          raise NotImplementedError
        end

        def order_held(order:, actor_id:, reason:, now:)
          raise NotImplementedError
        end

        def order_expired(order:, now:)
          raise NotImplementedError
        end
      end
    end
  end
end
