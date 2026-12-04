module Preparation
  module Application
    module Ports
      module UnitOfWork
        class Conflict < StandardError; end
        class IntegrityFailure < StandardError; end

        def call(&)
          raise NotImplementedError
        end
      end
    end
  end
end
