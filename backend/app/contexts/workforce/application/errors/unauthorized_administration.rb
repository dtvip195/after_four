module Workforce
  module Application
    module Errors
      class UnauthorizedAdministration < StandardError
        def initialize
          super("trusted Workforce administration authorization is required")
        end
      end
    end
  end
end
