module Identity
  module Infrastructure
    module Adapters
      class TransitionalPlatformRootAuthentication
        include Application::Ports::PrivilegedAuthentication

        Result = Application::Contracts::PrivilegedAuthenticationResult
        RootRecord = Persistence::PlatformRootIdentityRecord

        TARGET_OPERATIONS = %i[
          issue_bootstrap bootstrap_initialize bootstrap_restart bootstrap_confirm
          migration_initialize migration_restart migration_confirm authentication_verify
          authenticate_session verify_csrf sign_out step_up_options step_up_verify assurance_valid
          pin_reset_start pin_reset_complete totp_recovery_start totp_recovery_confirm
        ].freeze
        LEGACY_ALIASES = {
          authentication_options: :authentication_options,
          legacy_authentication_options: :authentication_options,
          legacy_authentication_verify: :authentication_verify
        }.freeze
        LEGACY_OPERATIONS = %i[
          resume_bootstrap bootstrap_status bootstrap_options bootstrap_verify
          bootstrap_existing_credential_options bootstrap_existing_credential_verify
          factor_options factor_verify factor_revoke rotate_recovery_materials
          initiate_recovery approve_recovery authorize_recovery cancel_recovery
          recovery_options recovery_verify
        ].freeze

        def initialize(target:, legacy:)
          @target = target
          @legacy = legacy
        end

        def call(operation:, input:)
          if TARGET_OPERATIONS.include?(operation)
            target.call(operation:, input:)
          elsif LEGACY_ALIASES.key?(operation)
            return Result.failure if target_policy_active?

            legacy.call(operation: LEGACY_ALIASES.fetch(operation), input:)
          elsif LEGACY_OPERATIONS.include?(operation)
            return Result.failure if target_policy_active?

            legacy.call(operation:, input:)
          else
            Result.failure
          end
        end

        private

        attr_reader :target, :legacy

        def target_policy_active?
          RootRecord.where(
            singleton_key: 1,
            status: "active",
            authentication_policy_version: PinTotpPlatformRootAuthentication::POLICY_VERSION
          ).where.not(pin_digest: nil).where.not(totp_secret: nil).exists?
        end
      end
    end
  end
end
