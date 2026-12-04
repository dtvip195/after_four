module Catalog
  module Application
    module UseCases
      class ManageMasterData
        include AuthorizationGuard

        def initialize(repository:)
          @repository = repository
        end

        def create_category(authorization:, scope:, attributes:)
          require_authorization!(authorization, :category_create)
          repository.create_category(scope:, attributes:)
        end

        def update_category(authorization:, scope:, id:, attributes:, expected_version:)
          require_authorization!(authorization, :category_update)
          repository.update_category(scope:, id:, attributes:, expected_version:)
        end

        def transition_category(authorization:, scope:, id:, action:, reason:, expected_version:)
          require_authorization!(authorization, :category_transition)
          transition_record(:category, scope:, id:, action:, reason:, expected_version:)
        end

        def create_product(authorization:, scope:, attributes:)
          require_authorization!(authorization, :product_create)
          repository.create_product(scope:, attributes:)
        end

        def update_product(authorization:, scope:, id:, attributes:, expected_version:)
          require_authorization!(authorization, :product_update)
          repository.update_product(scope:, id:, attributes:, expected_version:)
        end

        def transition_product(authorization:, **)
          require_authorization!(authorization, :product_transition)
          raise Errors::PolicyDecisionRequired, "ODB-CAT-39_PRODUCT_LIFECYCLE_POLICY"
        end

        def create_variant(authorization:, scope:, attributes:)
          require_authorization!(authorization, :variant_create)
          repository.create_variant(scope:, attributes:)
        end

        def update_variant(authorization:, scope:, id:, attributes:, expected_version:)
          require_authorization!(authorization, :variant_update)
          repository.update_variant(scope:, id:, attributes:, expected_version:)
        end

        def transition_variant(authorization:, scope:, id:, action:, reason:, expected_version:)
          require_authorization!(authorization, :variant_transition)
          transition_record(:variant, scope:, id:, action:, reason:, expected_version:)
        end

        private

        attr_reader :repository

        def transition_record(type, scope:, id:, action:, reason:, expected_version:)
          current = repository.lifecycle_status(type:, scope:, id:)
          target = Domain::Services::LifecyclePolicy.target_for(action)
          unless Domain::Services::LifecyclePolicy.allowed?(from: current, to: target)
            raise Errors::ValidationFailed, { lifecycle_status: [ "transition is not allowed" ] }
          end
          normalized_reason = if Domain::Services::LifecyclePolicy.reason_required?(action)
            Domain::ValueObjects::ChangeReason.new(reason).to_s
          end
          repository.transition(
            type:,
            scope:,
            id:,
            target:,
            action:,
            reason: normalized_reason,
            expected_version:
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
