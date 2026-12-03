module Catalog
  module Application
    module Ports
      module PricePublicationPolicy
        Result = Data.define(:allowed, :decision_reference, :reason) do
          def allowed? = allowed
        end

        def evaluate(**) = raise NotImplementedError
      end
    end
  end
end
