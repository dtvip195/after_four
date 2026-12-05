module Payments
  module Application
    module UseCases
      class ApproveRefund
        def initialize(refund_repository:, audit_log:, unit_of_work:, clock:)
          @refund_repository = refund_repository
          @audit_log = audit_log
          @unit_of_work = unit_of_work
          @clock = clock
        end

        def call(refund_id:, order_id:, idempotency_key:, authorization:, session_secret:)
          validate!(idempotency_key, authorization)
          result = nil
          unit_of_work.call do |transaction|
            now = clock.call
            result = refund_repository.approve(
              transaction: transaction,
              refund_id: refund_id,
              organization_id: authorization.organization_id,
              branch_id: authorization.branch_id,
              order_id: order_id,
              idempotency_key: idempotency_key,
              authorization: authorization,
              session_secret: session_secret,
              now: now
            )
            unless result.replayed || result.audit_recorded
              audit_log.refund_approved(
                transaction: transaction,
                refund: result.refund,
                authorization: authorization,
                idempotency_key: idempotency_key,
                before_state: refund_state(result.refund, "requested"),
                now: now
              )
            end
          end
          result
        rescue Application::Ports::RefundRepository::NotFound
          raise Domain::Errors::RuleViolation.new("resource_not_found", "Refund was not found")
        end

        private

        attr_reader :refund_repository, :audit_log, :unit_of_work, :clock

        def validate!(idempotency_key, authorization)
          return if Contracts::FinancialOperationAuthorization.trusted?(authorization) &&
            authorization.capability == "pos.payments.refund.approve" &&
            authorization.authority_kind == :owner &&
            idempotency_key.is_a?(String) && idempotency_key.length.between?(16, 200)

          raise Domain::Errors::RuleViolation.new("forbidden", "Refund approval is not authorized")
        end

        def refund_state(refund, status)
          {
            "status" => status,
            "amount" => refund.amount,
            "currency_code" => refund.currency_code,
            "refund_method" => refund.refund_method,
            "latest_failure_code" => nil
          }
        end
      end
    end
  end
end
