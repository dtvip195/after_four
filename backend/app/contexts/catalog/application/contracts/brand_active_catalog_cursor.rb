module Catalog
  module Application
    module Contracts
      class BrandActiveCatalogCursor
        attr_reader :category_position, :product_name, :product_id

        def initialize(category_position:, product_name:, product_id:)
          unless category_position.is_a?(Integer) && category_position >= 0 &&
              product_name.is_a?(String) && !product_name.empty? &&
              product_id.is_a?(String) && BrandReference::UUID_PATTERN.match?(product_id)
            raise ArgumentError, "invalid Brand-active Catalog cursor"
          end

          @category_position = category_position
          @product_name = product_name.dup.freeze
          @product_id = product_id.dup.freeze
          freeze
        end
      end
    end
  end
end
