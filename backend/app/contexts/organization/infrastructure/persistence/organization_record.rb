module Organization
  module Infrastructure
    module Persistence
      class OrganizationRecord < ApplicationRecord
        self.table_name = "organizations"

        ASCII_CONTENT_PATTERN = /\A(?=.*[^ \t\n\r\f\v]).*\z/m

        has_many :brands,
          class_name: "Organization::Infrastructure::Persistence::BrandRecord",
          foreign_key: :organization_id,
          inverse_of: :organization,
          dependent: :restrict_with_exception

        belongs_to :owning_brand,
          class_name: "Organization::Infrastructure::Persistence::BrandRecord",
          foreign_key: :brand_id,
          inverse_of: :organizations

        has_many :branches,
          class_name: "Organization::Infrastructure::Persistence::BranchRecord",
          foreign_key: :organization_id,
          inverse_of: :organization,
          dependent: :restrict_with_exception

        validates :brand_id, :platform_status, presence: true
        validates :name, length: { maximum: 200 }, format: { with: ASCII_CONTENT_PATTERN }
        validates :platform_status, inclusion: { in: %w[active suspended closed] }

        def to_domain
          Domain::Entities::Organization.new(
            id: id,
            brand_id: brand_id,
            name: name,
            platform_status: platform_status,
            brands: brands.map(&:to_domain)
          )
        end
      end
    end
  end
end
