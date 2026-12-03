module Catalog
  module Domain
    module Services
      class ModifierSelectionValidator
        Result = Data.define(:valid, :reasons) do
          def valid? = valid
        end

        def call(groups:, selections:)
          reasons = []
          known_groups = groups.to_h { |group| [ group.id, group ] }

          selections.each_key do |group_id|
            reasons << :modifier_group_not_permitted unless known_groups.key?(group_id)
          end

          groups.each do |group|
            selected = selections.fetch(group.id, [])
            reasons << :invalid_modifier_configuration unless group.active?
            reasons << :modifier_minimum_not_met if selected.length < group.minimum_selections
            reasons << :modifier_maximum_exceeded if selected.length > group.maximum_selections
            reasons << :modifier_option_not_permitted unless selected.all? { |id| group.option_ids.include?(id) }
            reasons << :modifier_option_duplicated unless selected.uniq.length == selected.length
          end

          reasons = reasons.uniq.freeze
          Result.new(valid: reasons.empty?, reasons: reasons)
        end
      end
    end
  end
end
