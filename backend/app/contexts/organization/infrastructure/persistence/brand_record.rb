module Organization
  module Infrastructure
    module Persistence
      class BrandRecord < ApplicationRecord
        self.table_name = "brands"

        ASCII_CONTENT_PATTERN = /\A(?=.*[^ \t\n\r\f\v]).*\z/m

        belongs_to :organization,
          class_name: "Organization::Infrastructure::Persistence::OrganizationRecord",
          foreign_key: :organization_id,
          inverse_of: :brands
        has_many :branches,
          class_name: "Organization::Infrastructure::Persistence::BranchRecord",
          foreign_key: :brand_id,
          inverse_of: :brand,
          dependent: :restrict_with_exception

        has_many :organizations,
          class_name: "Organization::Infrastructure::Persistence::OrganizationRecord",
          foreign_key: :brand_id,
          inverse_of: :owning_brand,
          dependent: :restrict_with_exception

        validates :organization_id, :slug, :platform_status, presence: true
        validates :name, length: { maximum: 200 }, format: { with: ASCII_CONTENT_PATTERN }
        validates :slug, length: { maximum: 100 }, format: { with: /\A[a-z0-9](?:[a-z0-9-]{0,98}[a-z0-9])?\z/ }
        validates :platform_status, inclusion: { in: %w[active suspended closed] }

        def to_domain
          Domain::Entities::Brand.new(
            id: id,
            organization_id: organization_id,
            name: name,
            slug: slug,
            platform_status: platform_status,
            branches: branches.map(&:to_domain)
          )
        end
      end
    end
  end
end
