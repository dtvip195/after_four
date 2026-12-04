module Catalog
  module Application
    module UseCases
      class ManageModifiers
        include AuthorizationGuard

        def initialize(repository:)
          @repository = repository
        end

        def create_group(authorization:, scope:, attributes:)
          require_authorization!(authorization, :modifier_group_create)
          repository.create_modifier_group(scope:, attributes:)
        end

        def update_group(authorization:, scope:, id:, attributes:, expected_version:)
          require_authorization!(authorization, :modifier_group_update)
          repository.update_modifier_group(scope:, id:, attributes:, expected_version:)
        end

        def transition_group(authorization:, scope:, id:, action:, reason:, expected_version:)
          require_authorization!(authorization, :modifier_group_transition)
          transition(:modifier_group, scope:, id:, action:, reason:, expected_version:)
        end

        def create_option(authorization:, scope:, attributes:)
          require_authorization!(authorization, :modifier_option_create)
          repository.create_modifier_option(scope:, attributes:)
        end

        def update_option(authorization:, scope:, id:, attributes:, expected_version:)
          require_authorization!(authorization, :modifier_option_update)
          repository.update_modifier_option(scope:, id:, attributes:, expected_version:)
        end

        def transition_option(authorization:, scope:, id:, action:, reason:, expected_version:)
          require_authorization!(authorization, :modifier_option_transition)
          transition(:modifier_option, scope:, id:, action:, reason:, expected_version:)
        end

        def upsert_application(authorization:, scope:, attributes:)
          require_authorization!(authorization, :modifier_application_upsert)
          repository.upsert_modifier_application(scope:, attributes:)
        end

        private

        attr_reader :repository

        def transition(type, scope:, id:, action:, reason:, expected_version:)
          current = repository.lifecycle_status(type:, scope:, id:)
          target = Domain::Services::LifecyclePolicy.target_for(action)
          unless Domain::Services::LifecyclePolicy.allowed?(from: current, to: target)
            raise Errors::ValidationFailed, { lifecycle_status: [ "transition is not allowed" ] }
          end
          normalized_reason = if Domain::Services::LifecyclePolicy.reason_required?(action)
            Domain::ValueObjects::ChangeReason.new(reason).to_s
          end
          repository.transition(
            type:, scope:, id:, target:, action:, reason: normalized_reason, expected_version:
          )
        rescue KeyError
          raise Errors::ValidationFailed, { action: [ "is not supported" ] }
        rescue ArgumentError => error
          raise Errors::ValidationFailed, { reason: [ error.message ] }
        end
      end
    end
  end
end
