module Payments
  module Application
    module Ports
      module RefundRepository
        class NotFound < StandardError; end

        ExecutionAttempt = Data.define(
          :id, :attempt_sequence, :outcome, :refund_method, :evidence_digest,
          :external_reference_digest, :failure_code, :actor_id, :executed_at
        )
        Refund = Data.define(
          :id, :organization_id, :branch_id, :order_id, :payment_id, :amount,
          :currency_code, :refund_method, :status, :requested_by_actor_id,
          :requested_at, :approved_at, :succeeded_at, :latest_failure_code,
          :execution_attempts
        )
        Result = Data.define(:refund, :replayed, :audit_recorded)

        def request(**)
          raise NotImplementedError
        end

        def approve(**)
          raise NotImplementedError
        end

        def find_for_execution(**)
          raise NotImplementedError
        end

        def record_execution(**)
          raise NotImplementedError
        end
      end
    end
  end
end
