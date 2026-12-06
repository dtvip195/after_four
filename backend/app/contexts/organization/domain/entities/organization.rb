module Organization
  module Domain
    module Entities
      class Organization
        attr_reader :id, :brand_id, :name, :platform_status, :brands

        def initialize(id:, name:, brand_id: nil, platform_status: "active", brands: [])
          @id = id
          @brand_id = brand_id
          @name = name
          @platform_status = platform_status
          @brands = brands
        end
      end
    end
  end
end
