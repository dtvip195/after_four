module BrandManagement
  module Application
    module Errors
      class UnexpectedFailure < StandardError
        MESSAGE = "Brand scope resolution terminated unexpectedly".freeze

        def initialize(_message = MESSAGE)
          super(MESSAGE)
        end
      end
    end
  end
end
