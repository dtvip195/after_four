module Payments
  module Application
    module Ports
      module PaymentRepository
        class NotFound < StandardError; end
        class PaymentNotLocked < StandardError; end

        def lock_by_order_id(_order_id)
          raise NotImplementedError
        end

        def save(_payment, transaction: nil, transition_context_id: nil)
          raise NotImplementedError
        end
      end
    end
  end
end
