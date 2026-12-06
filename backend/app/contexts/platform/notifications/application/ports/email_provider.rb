module Platform
  module Notifications
    module Application
      module Ports
        module EmailProvider
          def deliver(claim:)
            raise NotImplementedError
          end
        end
      end
    end
  end
end
