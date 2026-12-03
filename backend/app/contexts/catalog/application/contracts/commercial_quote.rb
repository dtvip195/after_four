module Catalog
  module Application
    module Contracts
      CommercialQuote = Data.define(
        :variant_id,
        :branch_id,
        :category_id,
        :category_name,
        :product_id,
        :product_name,
        :variant_name,
        :sellable,
        :accepted,
        :rejection_reasons,
        :price,
        :modifier_groups,
        :selections_valid,
        :selection_reasons,
        :menu_revision,
        :evaluated_at
      ) do
        def initialize(rejection_reasons:, modifier_groups:, selection_reasons:, **attributes)
          super(
            rejection_reasons: rejection_reasons.dup.freeze,
            modifier_groups: modifier_groups.dup.freeze,
            selection_reasons: selection_reasons.dup.freeze,
            **attributes
          )
        end

        def sellable? = sellable
        def accepted? = accepted
      end
    end
  end
end
