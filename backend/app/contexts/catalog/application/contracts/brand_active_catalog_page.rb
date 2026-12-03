module Catalog
  module Application
    module Contracts
      BrandActiveCatalogPage = Data.define(:products, :limit, :next_cursor) do
        def initialize(products:, **)
          super(products: products.dup.freeze, **)
        end
      end
    end
  end
end
