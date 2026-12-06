module Platform
  module Notifications
    module Application
      module Ports
        module WebhookVerifier
          def verify(payload:, headers:)
            raise NotImplementedError
          end
        end
      end
    end
  end
end
