module Payments
  module Application
    module UseCases
      class RequestRefund
        def initialize(
          order_gateway:, payment_repository:, refund_repository:, audit_log:, unit_of_work:, clock:
        )
          @order_gateway = order_gateway
          @payment_repository = payment_repository
          @refund_repository = refund_repository
          @audit_log = audit_log
          @unit_of_work = unit_of_work
          @clock = clock
        end

        def call(
          order_id:, amount:, idempotency_key:, authorization:, session_secret:
        )
          amount = validate!(amount:, idempotency_key:, authorization:)
          result = nil
          unit_of_work.call do |transaction|
            order = order_gateway.lock(order_id)
            validate_scope!(order, authorization)
            payment = payment_repository.lock_by_order_id(order.id.to_s)
            if amount > payment.refundable_amount
              raise Domain::Errors::RuleViolation.new(
                "refundable_amount_exceeded", "Refund amount exceeds the refundable balance"
              )
            end
            refund_method = Domain::Policies::RefundPolicy.refund_method(
              payment.successful_settlement_method
            )
            now = clock.call
            result = refund_repository.request(
              transaction: transaction,
              payment: payment,
              organization_id: authorization.organization_id,
              branch_id: authorization.branch_id,
              order_id: order.id.to_s,
              amount: amount,
              refund_method: refund_method,
              idempotency_key: idempotency_key,
              authorization: authorization,
              session_secret: session_secret,
              now: now
            )
            unless result.replayed || result.audit_recorded
              audit_log.refund_requested(
                transaction: transaction,
                refund: result.refund,
                authorization: authorization,
                idempotency_key: idempotency_key,
                now: now
              )
            end
          end
          result
        rescue Application::Ports::PaymentRepository::NotFound,
          Application::Ports::RefundRepository::NotFound
          raise Domain::Errors::RuleViolation.new("resource_not_found", "Refund target was not found")
        end

        private

        attr_reader :order_gateway, :payment_repository, :refund_repository,
          :audit_log, :unit_of_work, :clock

        def validate!(amount:, idempotency_key:, authorization:)
          value = Integer(amount)
          valid = Contracts::FinancialOperationAuthorization.trusted?(authorization) &&
            authorization.capability == "pos.payments.refund.request" && value.positive? &&
            idempotency_key.is_a?(String) && idempotency_key.length.between?(16, 200)
          return value if valid

          raise Domain::Errors::RuleViolation.new("refund_request_invalid", "Refund request is invalid")
        rescue ArgumentError, TypeError
          raise Domain::Errors::RuleViolation.new("refund_request_invalid", "Refund request is invalid")
        end

        def validate_scope!(order, authorization)
          return if order.branch_id == authorization.branch_id

          raise Domain::Errors::RuleViolation.new("resource_not_found", "Refund target was not found")
        end
      end
    end
  end
end
