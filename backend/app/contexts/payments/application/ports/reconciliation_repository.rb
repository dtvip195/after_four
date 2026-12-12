module Payments
  module Application
    module Ports
      module ReconciliationRepository
        Evidence = Data.define(
          :id, :organization_id, :branch_id, :order_id, :payment_id, :source_type,
          :classification, :amount, :currency_code, :external_reference_digest,
          :evidence_digest, :recorded_by_actor_id, :observed_at,
          :beneficiary_configuration_version, :beneficiary_configuration_digest
        )
        Case = Data.define(
          :id, :organization_id, :branch_id, :order_id, :payment_id, :evidence,
          :classification, :status, :opened_by_actor_id, :opened_at, :resolved_at
        )
        Result = Data.define(:reconciliation_case, :replayed, :audit_recorded)

        class NotFound < StandardError; end

        def reference_state(**)
          raise NotImplementedError
        end

        def record_evidence(**)
          raise NotImplementedError
        end

        def approve(**)
          raise NotImplementedError
        end

        def decide(**)
          raise NotImplementedError
        end
      end
    end
  end
end
