module Catalog
  module Application
    module Contracts
      class BranchCommercialMenuCursor
        attr_reader :position, :assortment_id

        def initialize(position:, assortment_id:)
          unless position.is_a?(Integer) && position >= 0 &&
              assortment_id.is_a?(String) && BrandReference::UUID_PATTERN.match?(assortment_id)
            raise ArgumentError, "invalid Branch commercial menu cursor"
          end

          @position = position
          @assortment_id = assortment_id.dup.freeze
          freeze
        end
      end
    end
  end
end
