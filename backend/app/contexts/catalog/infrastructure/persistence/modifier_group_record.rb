module Catalog
  module Infrastructure
    module Persistence
      class ModifierGroupRecord < ApplicationRecord
        self.table_name = "catalog_modifier_groups"

        has_many :modifier_options,
          class_name: "Catalog::Infrastructure::Persistence::ModifierOptionRecord",
          foreign_key: :modifier_group_id,
          inverse_of: :modifier_group,
          dependent: :restrict_with_exception

        validates :brand_id, presence: true
        validates :code, length: { maximum: 64 }, format: { with: /\A[A-Z0-9_-]+\z/ }
        validates :name, presence: true, length: { maximum: 150 }
        validates :minimum_selections,
          numericality: { only_integer: true, greater_than_or_equal_to: 0 }
        validates :maximum_selections,
          numericality: { only_integer: true, greater_than: 0 }
        validates :position, numericality: { only_integer: true, greater_than_or_equal_to: 0 }
        validates :lifecycle_status, inclusion: { in: Domain::Entities::ModifierGroup::LIFECYCLE_STATUSES }
        validate :selection_cardinality

        def to_domain
          Domain::Entities::ModifierGroup.new(
            id: id,
            brand_id: brand_id,
            code: code,
            name: name,
            minimum_selections: minimum_selections,
            maximum_selections: maximum_selections,
            lifecycle_status: lifecycle_status,
            position: position,
            option_ids: modifier_options.where(lifecycle_status: "active").order(:position, :id).pluck(:id)
          )
        end

        private

        def selection_cardinality
          return unless minimum_selections && maximum_selections
          return if maximum_selections >= minimum_selections

          errors.add(:maximum_selections, "must be at least minimum_selections")
        end
      end
    end
  end
end
