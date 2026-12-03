module Catalog
  module Application
    module Contracts
      class BranchCommercialMenuPageRequest
        DEFAULT_LIMIT = 25
        MAX_LIMIT = 50

        attr_reader :cursor, :limit

        def initialize(cursor:, limit:)
          unless cursor.nil? || cursor.instance_of?(BranchCommercialMenuCursor)
            raise ArgumentError, "cursor must be typed or nil"
          end
          unless limit.is_a?(Integer) && limit.between?(1, MAX_LIMIT)
            raise ArgumentError, "limit must be between 1 and #{MAX_LIMIT}"
          end

          @cursor = cursor
          @limit = limit
          freeze
        end
      end
    end
  end
end
