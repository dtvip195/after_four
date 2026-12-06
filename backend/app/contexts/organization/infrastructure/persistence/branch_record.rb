module Organization
  module Infrastructure
    module Persistence
      class BranchRecord < ApplicationRecord
        self.table_name = "branches"

        ASCII_CONTENT_PATTERN = /\A(?=.*[^ \t\n\r\f\v]).*\z/m

        belongs_to :brand,
          class_name: "Organization::Infrastructure::Persistence::BrandRecord",
          foreign_key: :brand_id,
          inverse_of: :branches

        belongs_to :organization,
          class_name: "Organization::Infrastructure::Persistence::OrganizationRecord",
          foreign_key: :organization_id,
          inverse_of: :branches

        validates :organization_id, :platform_status, presence: true
        validates :name, length: { maximum: 200 }, format: { with: ASCII_CONTENT_PATTERN }
        validates :timezone_name, length: { maximum: 100 }, format: { with: ASCII_CONTENT_PATTERN }
        validates :platform_status, inclusion: { in: %w[active suspended closed] }

        def to_domain
          Domain::Entities::Branch.new(
            id: id,
            organization_id: organization_id,
            brand_id: brand_id,
            name: name,
            timezone_name: timezone_name,
            platform_status: platform_status
          )
        end
      end
    end
  end
end
