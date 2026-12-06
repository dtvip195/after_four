module Organization
  module Domain
    module Entities
      class Branch
        attr_reader :id, :organization_id, :brand_id, :name, :timezone_name, :platform_status

        def initialize(id:, brand_id:, name:, timezone_name:, organization_id: nil, platform_status: "active")
          @id = id
          @organization_id = organization_id
          @brand_id = brand_id
          @name = name
          @timezone_name = timezone_name
          @platform_status = platform_status
        end
      end
    end
  end
end
