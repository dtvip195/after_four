module Catalog
  module Application
    module Contracts
      BranchCommercialMenuPage = Data.define(:quotes, :limit, :next_cursor) do
        def initialize(quotes:, **attributes)
          super(quotes: quotes.dup.freeze, **attributes)
        end
      end
    end
  end
end
