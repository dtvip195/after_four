module Catalog
  module Domain
    module Services
      class SellabilityDecision
        Result = Data.define(:sellable, :reasons) do
          def sellable? = sellable
        end

        CONDITIONS = {
          category_active: :category_inactive,
          product_active: :product_inactive,
          variant_active: :variant_inactive,
          assigned_to_branch: :not_assigned_to_branch,
          branch_available: :branch_assortment_disabled,
          published_menu: :menu_not_published,
          effective_price: :no_effective_published_price,
          modifier_configuration_valid: :invalid_modifier_configuration
        }.freeze

        def self.evaluate(**conditions)
          unless conditions.keys.sort == CONDITIONS.keys.sort &&
              conditions.values.all? { |value| true.equal?(value) || false.equal?(value) }
            raise ArgumentError, "Sellability requires every boolean condition"
          end

          reasons = CONDITIONS.filter_map { |condition, reason| reason unless conditions.fetch(condition) }
          Result.new(sellable: reasons.empty?, reasons: reasons.freeze)
        end
      end
    end
  end
end
