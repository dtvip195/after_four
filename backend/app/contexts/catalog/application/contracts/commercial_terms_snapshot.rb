module Catalog
  module Application
    module Contracts
      CommercialTermsSnapshot = Data.define(
        :variant_id,
        :branch_id,
        :category_id,
        :category_name,
        :category_active,
        :product_id,
        :product_name,
        :product_active,
        :variant_name,
        :variant_active,
        :assigned_to_branch,
        :branch_available,
        :published_menu,
        :menu_revision,
        :price,
        :modifier_groups,
        :modifier_configuration_valid
      ) do
        def initialize(modifier_groups:, **attributes)
          super(modifier_groups: modifier_groups.dup.freeze, **attributes)
        end
      end
    end
  end
end
