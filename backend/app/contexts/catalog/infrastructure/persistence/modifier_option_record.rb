module Catalog
  module Infrastructure
    module Persistence
      class ModifierOptionRecord < ApplicationRecord
        self.table_name = "catalog_modifier_options"

        belongs_to :modifier_group,
          class_name: "Catalog::Infrastructure::Persistence::ModifierGroupRecord",
          foreign_key: :modifier_group_id,
          inverse_of: :modifier_options

        validates :brand_id, presence: true
        validates :code, length: { maximum: 64 }, format: { with: /\A[A-Z0-9_-]+\z/ }
        validates :name, presence: true, length: { maximum: 150 }
        validates :position, numericality: { only_integer: true, greater_than_or_equal_to: 0 }
        validates :lifecycle_status, inclusion: { in: Domain::Entities::ModifierGroup::LIFECYCLE_STATUSES }
      end
    end
  end
end
