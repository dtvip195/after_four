module Identity
  module Infrastructure
    module Adapters
      class TransitionalOwnerAuthentication
        TARGET_OPERATIONS = %i[
          authentication_verify authenticate_session verify_csrf sign_out
          step_up_options step_up_verify assurance_valid
        ].freeze
        LEGACY_OPERATIONS = {
          invitation_options: :invitation_options,
          invitation_verify: :invitation_verify,
          authentication_options: :authentication_options,
          factor_options: :factor_options,
          factor_verify: :factor_verify,
          factor_revoke: :factor_revoke,
          recovery_options: :recovery_options,
          recovery_verify: :recovery_verify,
          legacy_invitation_options: :invitation_options,
          legacy_invitation_verify: :invitation_verify,
          legacy_authentication_options: :authentication_options,
          legacy_authentication_verify: :authentication_verify,
          legacy_factor_options: :factor_options,
          legacy_factor_verify: :factor_verify,
          legacy_factor_revoke: :factor_revoke,
          legacy_recovery_options: :recovery_options,
          legacy_recovery_verify: :recovery_verify
        }.freeze

        def initialize(target:, legacy:)
          @target = target
          @legacy = legacy
        end

        def call(operation:, input:)
          if operation == :authenticate_session
            result = target.call(operation:, input:)
            return result if result.success?

            return legacy.call(operation:, input:)
          end
          if %i[verify_csrf step_up_options step_up_verify assurance_valid].include?(operation)
            context = input[:context]
            adapter = context&.respond_to?(:brand_id) && context.brand_id ? target : legacy
            return adapter.call(operation:, input: operation_input(operation, input, adapter:))
          end
          if operation == :sign_out
            target.call(operation:, input:)
            return legacy.call(operation:, input:)
          end
          return target.call(operation:, input:) if TARGET_OPERATIONS.include?(operation)

          legacy_operation = LEGACY_OPERATIONS[operation]
          return Application::Contracts::PrivilegedAuthenticationResult.failure unless legacy_operation

          legacy.call(operation: legacy_operation, input:)
        end

        private

        attr_reader :target, :legacy

        def operation_input(operation, input, adapter:)
          return input unless operation == :step_up_verify

          keys = if adapter.equal?(target)
            %i[context action_code password target_id intent]
          else
            %i[context ceremony_id credential target_id intent]
          end
          input.slice(*keys)
        end
      end
    end
  end
end
