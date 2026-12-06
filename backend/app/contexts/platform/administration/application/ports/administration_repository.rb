module Platform
  module Administration
    module Application
      module Ports
        module AdministrationRepository
          def call(operation:, context:, input:)
            raise NotImplementedError
          end
        end
      end
    end
  end
end
