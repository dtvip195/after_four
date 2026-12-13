module Payments
  module Application
    module UseCases
      class ExecuteRefund
        def initialize(
          refund_repository:, execution_gateway:, audit_log:, unit_of_work:, clock:,
          cash_ledger: Application::Ports::CashLedger::Null.new,
          loyalty_gateway: Application::Ports::LoyaltyGateway::Null.new
        )
          @refund_repository = refund_repository
          @execution_gateway = execution_gateway
          @audit_log = audit_log
          @unit_of_work = unit_of_work
          @clock = clock
          @cash_ledger = cash_ledger
          @loyalty_gateway = loyalty_gateway
        end

        def call(
          refund_id:, order_id:, idempotency_key:, authorization:, session_secret:,
          evidence_digest: nil, external_reference: nil, failure_reason: nil
        )
          validate!(idempotency_key, authorization)
          result = nil
          unit_of_work.call do |transaction|
            refund = refund_repository.find_for_execution(
              transaction: transaction,
              refund_id: refund_id,
              organization_id: authorization.organization_id,
              branch_id: authorization.branch_id,
              order_id: order_id,
              authorization: authorization,
              session_secret: session_secret
            )
            decision = execution_gateway.decide(
              refund: refund,
              evidence_digest: evidence_digest,
              external_reference: external_reference,
              failure_reason: failure_reason
            )
            now = clock.call
            result = refund_repository.record_execution(
              transaction: transaction,
              refund_id: refund_id,
              organization_id: authorization.organization_id,
              branch_id: authorization.branch_id,
              order_id: order_id,
              decision: decision,
              idempotency_key: idempotency_key,
              authorization: authorization,
              session_secret: session_secret,
              now: now
            )
            if !result.replayed && result.refund.refund_method == "cash_manual" &&
                result.refund.execution_attempts.last&.outcome == "succeeded"
              cash_ledger.record_refund(
                transaction: transaction,
                authorization: authorization,
                refund: result.refund,
                attempt: result.refund.execution_attempts.last,
                occurred_at: now
              )
            end
            unless result.replayed || result.audit_recorded
              audit_log.execution_recorded(
                transaction: transaction,
                refund: result.refund,
                authorization: authorization,
                idempotency_key: idempotency_key,
                before_state: refund_state(refund),
                attempt: result.refund.execution_attempts.last,
                now: now
              )
            end
            if !result.replayed && result.refund.status == "succeeded"
              loyalty_gateway.record_refund_reversal(
                transaction: transaction,
                refund: result.refund,
                actor_id: authorization.actor_id,
                occurred_at: now
              )
            end
          end
          result
        rescue Application::Ports::RefundRepository::NotFound
          raise Domain::Errors::RuleViolation.new("resource_not_found", "Refund was not found")
        end

        private

        attr_reader :refund_repository, :execution_gateway, :audit_log, :unit_of_work, :clock,
          :cash_ledger, :loyalty_gateway

        def validate!(idempotency_key, authorization)
          return if Contracts::FinancialOperationAuthorization.trusted?(authorization) &&
            authorization.capability == "pos.payments.refund.execute" &&
            idempotency_key.is_a?(String) && idempotency_key.length.between?(16, 200)

          raise Domain::Errors::RuleViolation.new("forbidden", "Refund execution is not authorized")
        end

        def refund_state(refund)
          {
            "status" => refund.status,
            "amount" => refund.amount,
            "currency_code" => refund.currency_code,
            "refund_method" => refund.refund_method,
            "latest_failure_code" => refund.latest_failure_code
          }
        end
      end
    end
  end
end
