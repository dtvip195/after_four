module BrandManagement
  module Infrastructure
    module Persistence
      class BrandRecord < ApplicationRecord
        self.table_name = "brands"

        has_many :branches,
          class_name: "BrandManagement::Infrastructure::Persistence::BranchRecord",
          foreign_key: :brand_id,
          inverse_of: :brand,
          dependent: :restrict_with_exception

        validates :name, :slug, :platform_status, presence: true
        validates :name, length: { maximum: 200 }
        validates :slug,
          length: { maximum: 100 },
          format: { with: /\A[a-z0-9](?:[a-z0-9-]{0,98}[a-z0-9])?\z/ }
        validates :platform_status, inclusion: { in: %w[active suspended closed] }

        def to_domain
          Domain::Entities::Brand.new(
            id:,
            name:,
            slug:,
            status: platform_status
          )
        end
      end
    end
  end
end
