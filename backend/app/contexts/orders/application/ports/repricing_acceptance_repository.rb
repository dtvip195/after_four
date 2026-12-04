module Orders
  module Application
    module Ports
      module RepricingAcceptanceRepository
        Acceptance = Data.define(
          :id,
          :branch_id,
          :order_id,
          :order_item_id,
          :operation_type,
          :idempotency_key,
          :acceptance_sequence,
          :before_price_version_id,
          :after_price_version_id,
          :before_evidence_fingerprint,
          :after_evidence_fingerprint,
          :before_unit_price_amount,
          :after_unit_price_amount,
          :before_publication_decision_reference,
          :after_publication_decision_reference,
          :currency_code,
          :quantity,
          :actor_id,
          :accepted_at,
          :correlation_id
        )

        def next_sequence_for(order_item_id:)
          raise NotImplementedError
        end

        def append_all(_acceptances)
          raise NotImplementedError
        end
      end
    end
  end
end
