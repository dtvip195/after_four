module Catalog
  module Application
    module Errors
      class ValidationFailed < StandardError
        attr_reader :details

        def initialize(details = {})
          @details = details
          super("Catalog validation failed")
        end
      end
    end
  end
end
