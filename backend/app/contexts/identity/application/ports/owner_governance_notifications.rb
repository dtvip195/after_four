module Identity
  module Application
    module Ports
      module OwnerGovernanceNotifications
        def publish_resolution(proposal:, event:, participants:, invitation:, token:, title:, body:)
          raise NotImplementedError
        end
      end
    end
  end
end
