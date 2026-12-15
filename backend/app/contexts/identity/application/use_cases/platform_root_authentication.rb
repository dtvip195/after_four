module Identity
  module Application
    module UseCases
      class PlatformRootAuthentication
        OPERATIONS = %i[
          issue_bootstrap resume_bootstrap bootstrap_status bootstrap_options bootstrap_verify
          bootstrap_initialize bootstrap_restart bootstrap_confirm
          migration_initialize migration_restart migration_confirm
          bootstrap_existing_credential_options bootstrap_existing_credential_verify
          authentication_options legacy_authentication_options legacy_authentication_verify authentication_verify
          authenticate_session verify_csrf sign_out step_up_options step_up_verify
          factor_options factor_verify factor_revoke assurance_valid rotate_recovery_materials
          initiate_recovery approve_recovery authorize_recovery cancel_recovery
          recovery_options recovery_verify pin_reset_start pin_reset_complete
          totp_recovery_start totp_recovery_confirm
        ].freeze

        def initialize(adapter:)
          @adapter = adapter
        end

        def call(operation:, **input)
          raise ArgumentError, "unsupported Platform Root authentication operation" unless OPERATIONS.include?(operation)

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
