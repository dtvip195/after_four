module Catalog
  module Application
    module Contracts
      class BrandActiveCatalogPageRequest
        DEFAULT_LIMIT = 25
        MAX_LIMIT = 100
        attr_reader :cursor, :limit, :category_reference

        def initialize(cursor:, limit:, category_reference:)
          unless cursor.nil? || cursor.instance_of?(BrandActiveCatalogCursor)
            raise ArgumentError, "cursor must be typed or nil"
          end
          unless limit.is_a?(Integer) && limit.between?(1, MAX_LIMIT)
            raise ArgumentError, "limit must be between 1 and #{MAX_LIMIT}"
          end
          unless category_reference.nil? || category_reference.instance_of?(CategoryReference)
            raise ArgumentError, "category_reference must be typed or nil"
          end

          @cursor = cursor
          @limit = limit
          @category_reference = category_reference
          freeze
        end
      end
    end
  end
end
