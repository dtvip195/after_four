module BrandManagement
  module Application
    module Contracts
      class BrandAncestry
        attr_reader :brand_id

        def initialize(brand_id:)
          unless brand_id.is_a?(BrandReference)
            raise ArgumentError, "ancestry requires typed references"
          end

          @brand_id = brand_id
          freeze
        end
      end
    end
  end
end
