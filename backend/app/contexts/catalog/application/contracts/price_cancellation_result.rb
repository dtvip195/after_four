module Catalog
  module Application
    module Contracts
      PriceCancellationResult = Data.define(:change, :authorization, :operation)
    end
  end
end
