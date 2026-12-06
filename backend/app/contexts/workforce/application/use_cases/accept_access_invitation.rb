module Workforce
  module Application
    module UseCases
      class AcceptAccessInvitation
        def initialize(acceptance:)
          @acceptance = acceptance
        end

        def call(token:, password:, password_confirmation:)
          AccessInvitationResult.success(
            acceptance.accept(token:, password:, password_confirmation:)
          )
        rescue Ports::AccessInvitationAcceptance::InvalidInvitation
          AccessInvitationResult.failure("invitation_invalid")
        rescue Ports::AccessInvitationAcceptance::AcceptanceFailed, ArgumentError
          AccessInvitationResult.failure("invitation_acceptance_failed")
        end

        private

        attr_reader :acceptance
      end
    end
  end
end
