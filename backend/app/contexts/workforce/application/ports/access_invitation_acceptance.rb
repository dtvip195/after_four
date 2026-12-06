module Workforce
  module Application
    module Ports
      module AccessInvitationAcceptance
        InvalidInvitation = Class.new(StandardError)
        AcceptanceFailed = Class.new(StandardError)

        def accept(token:, password:, password_confirmation:)
          raise NotImplementedError
        end
      end
    end
  end
end
