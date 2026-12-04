module Catalog
  module Application
    module Errors
      class PolicyDecisionRequired < StandardError
        attr_reader :decision_reference

        def initialize(decision_reference)
          @decision_reference = decision_reference
          super("Owner policy decision is required")
        end
      end
    end
  end
end
