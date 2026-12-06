module Organization
  module Domain
    module Entities
      class Brand
        attr_reader :id, :organization_id, :name, :slug, :platform_status, :organizations, :branches

        def initialize(
          id:, organization_id:, name:, slug: nil, platform_status: "active", organizations: [], branches: []
        )
          @id = id
          @organization_id = organization_id
          @name = name
          @slug = slug
          @platform_status = platform_status
          @organizations = organizations
          @branches = branches
        end
      end
    end
  end
end
