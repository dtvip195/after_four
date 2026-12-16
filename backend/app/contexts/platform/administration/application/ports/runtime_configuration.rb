module Platform
  module Administration
    module Application
      module Ports
        module RuntimeConfiguration
          def snapshot
            raise NotImplementedError
          end
        end
      end
    end
  end
end
