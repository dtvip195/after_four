module Orders
  module Application
    module Contracts
      PreparationItemSnapshot = Data.define(
        :source_order_item_id, :product_id, :product_name, :variant_id, :variant_name,
        :modifier_snapshot, :quantity, :note, :confirmed_at, :price_version_id,
        :publication_decision_reference, :quote_evidence_fingerprint
      )
    end
  end
end
