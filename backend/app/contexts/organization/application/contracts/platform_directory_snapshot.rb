module Organization
  module Application
    module Contracts
      module PlatformDirectorySnapshot
        Brand = Data.define(
          :id,
          :name,
          :slug,
          :status,
          :compatibility_anchor_organization_id,
          :organization_count,
          :branch_count,
          :created_at,
          :updated_at
        )

        Organization = Data.define(
          :id,
          :brand_id,
          :name,
          :status,
          :branch_count,
          :created_at,
          :updated_at
        )

        Branch = Data.define(
          :id,
          :brand_id,
          :organization_id,
          :name,
          :timezone_name,
          :status,
          :created_at,
          :updated_at
        )
      end
    end
  end
end
