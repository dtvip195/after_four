module Identity
  module Application
    module UseCases
      class OwnerAuthentication
        OPERATIONS = %i[
          authentication_verify
          authenticate_session verify_csrf sign_out step_up_options step_up_verify
          assurance_valid
          legacy_invitation_options legacy_invitation_verify
          legacy_authentication_options legacy_authentication_verify
          legacy_factor_options legacy_factor_verify legacy_factor_revoke
          legacy_recovery_options legacy_recovery_verify
          invitation_options invitation_verify authentication_options
          factor_options factor_verify factor_revoke recovery_options recovery_verify
        ].freeze

        def initialize(adapter:)
          @adapter = adapter
        end

        def call(operation:, **input)
          raise ArgumentError, "unsupported Owner authentication operation" unless OPERATIONS.include?(operation)

          adapter.call(operation:, input: input.freeze)
        rescue ArgumentError, KeyError, TypeError
          Contracts::PrivilegedAuthenticationResult.failure
        end

        private

        attr_reader :adapter
      end
    end
  end
end
