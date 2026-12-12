module Orders
  module Application
    module Contracts
      OrderItemView = Data.define(
        :id, :category_id, :category_name, :product_id, :product_name, :variant_id,
        :variant_name, :modifier_snapshot, :price_version_id,
        :publication_decision_reference, :unit_price_amount, :quantity,
        :line_total_amount, :currency_code, :menu_revision, :quote_evaluated_at,
        :quote_accepted_at, :quote_evidence_fingerprint, :note, :confirmed_at
      )
    end
  end
end
