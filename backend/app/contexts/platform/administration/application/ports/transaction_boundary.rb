module Platform
  module Administration
    module Application
      module Ports
        module TransactionBoundary
          NotFound = Class.new(StandardError)
          Conflict = Class.new(StandardError)
          InvalidInput = Class.new(StandardError)

          def call
            raise NotImplementedError
          end

          def database_time
            raise NotImplementedError
          end
        end
      end
    end
  end
end
