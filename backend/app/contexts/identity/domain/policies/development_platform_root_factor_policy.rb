module Identity
  module Domain
    module Policies
      class DevelopmentPlatformRootFactorPolicy
        VERSION = "root-webauthn-dev-single-factor-v1"

        def version
          VERSION
        end

        def activation_allowed?(credentials)
          credentials.any? { |credential| credential.fetch(:revoked, false) == false }
        end
      end
    end
  end
end
