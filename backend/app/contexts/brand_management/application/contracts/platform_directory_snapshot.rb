module BrandManagement
  module Application
    module Contracts
      module PlatformDirectorySnapshot
        Brand = Data.define(
          :id,
          :name,
          :slug,
          :status,
          :branch_count,
          :created_at,
          :updated_at
        )

        Branch = Data.define(
          :id,
          :brand_id,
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
