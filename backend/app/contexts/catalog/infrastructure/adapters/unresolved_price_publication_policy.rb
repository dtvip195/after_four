module Catalog
  module Infrastructure
    module Adapters
      class UnresolvedPricePublicationPolicy
        include Application::Ports::PricePublicationPolicy

        def evaluate(**)
          Application::Ports::PricePublicationPolicy::Result.new(
            allowed: false,
            decision_reference: nil,
            reason: :owner_decision_required
          )
        end
      end
    end
  end
end
