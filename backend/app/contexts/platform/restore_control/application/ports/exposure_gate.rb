module Platform
  module RestoreControl
    module Application
      module Ports
        module ExposureGate
          def reconcile(accepted_generation:)
            raise NotImplementedError
          end
        end
      end
    end
  end
end
