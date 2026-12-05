module Payments
  module Application
    module Ports
      module AuditLog
        def amount_mismatch(
          transaction:, order:, payment:, attempt:, authorization:, settlement_reference: nil, actor_id:,
          correlation_id: nil, now:
        )
          raise NotImplementedError
        end

        def payment_confirmed(
          transaction:, order:, payment:, attempt:, dispatch:, review_case:, authorization:,
          settlement_reference: nil,
          actor_id:, correlation_id: nil, now:
        )
          raise NotImplementedError
        end
      end
    end
  end
end
