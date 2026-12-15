module BrandManagement
  module Infrastructure
    module Persistence
      class BranchRecord < ApplicationRecord
        self.table_name = "branches"

        belongs_to :brand,
          class_name: "BrandManagement::Infrastructure::Persistence::BrandRecord",
          inverse_of: :branches

        validates :name, :timezone_name, :platform_status, presence: true
        validates :name, length: { maximum: 200 }
        validates :timezone_name, length: { maximum: 100 }
        validates :platform_status, inclusion: { in: %w[active suspended closed] }

        def to_domain
          Domain::Entities::Branch.new(
            id:,
            brand_id:,
            name:,
            timezone_name:,
            status: platform_status
          )
        end
      end
    end
  end
end
