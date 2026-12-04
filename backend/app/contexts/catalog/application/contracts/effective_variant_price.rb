module Catalog
  module Application
    module Contracts
      EffectiveVariantPrice = Data.define(
        :variant_id, :branch_id, :price_version_id, :amount, :currency_code,
        :effective_from, :resolved_at, :publication_decision_reference
      ) do
        def initialize(publication_decision_reference: nil, **attributes)
          super(publication_decision_reference: publication_decision_reference, **attributes)
        end
      end
    end
  end
end
