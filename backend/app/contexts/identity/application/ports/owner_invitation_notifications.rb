module Identity
  module Application
    module Ports
      module OwnerInvitationNotifications
        def deliver(invitation:, token:, event:)
          raise NotImplementedError
        end
      end
    end
  end
end
