module Catalog
  module Domain
    module Services
      class BranchMenuCommercialCompleteness
        ModifierGroupFacts = Data.define(
          :status, :minimum_selections, :maximum_selections, :active_options
        )
        EntryFacts = Data.define(
          :category_status, :product_status, :variant_status,
          :effective_published_price, :modifier_groups
        )
        Result = Data.define(:complete, :reasons) do
          def complete? = complete
        end

        def self.evaluate(entries:)
          unless entries.instance_of?(Array) && entries.all? { |entry| entry.is_a?(EntryFacts) }
            raise ArgumentError, "Branch Menu entries must contain typed Domain facts"
          end

          reasons = entries.empty? ? [ :menu_empty ] : []
          entries.each do |entry|
            reasons << :category_inactive unless entry.category_status == "active"
            reasons << :product_inactive unless entry.product_status == "active"
            reasons << :variant_inactive unless entry.variant_status == "active"
            reasons << :no_effective_published_price unless entry.effective_published_price == true
            entry.modifier_groups.each do |group|
              unless group.is_a?(ModifierGroupFacts)
                raise ArgumentError, "Branch Menu modifier groups must contain typed Domain facts"
              end
              reasons << :modifier_group_inactive unless group.status == "active"
              unless group.minimum_selections <= group.active_options &&
                  group.maximum_selections <= group.active_options
                reasons << :modifier_cardinality_unsatisfied
              end
            end
          end

          stable_reasons = reasons.uniq.freeze
          Result.new(complete: stable_reasons.empty?, reasons: stable_reasons)
        end
      end
    end
  end
end
