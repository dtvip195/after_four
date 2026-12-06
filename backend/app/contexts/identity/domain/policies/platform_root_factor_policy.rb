module Identity
  module Domain
    module Policies
      class PlatformRootFactorPolicy
        MINIMUM_ACTIVE_FACTORS = 2

        def activation_allowed?(credentials)
          active = credentials.reject { |credential| credential.fetch(:revoked, false) }
          active.length >= MINIMUM_ACTIVE_FACTORS && active.any? do |credential|
            credential.fetch(:authenticator_attachment, nil) == "cross-platform" &&
              credential.fetch(:backup_eligible, true) == false
          end
        end
      end
    end
  end
end
