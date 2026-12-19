module Platform
  module Administration
    module Application
      class Console
        OPERATIONS = %i[
          overview list_brands show_brand create_brand update_brand transition_brand
          list_owners create_owner invite_owner revoke_owner_invitation
          emergency_suspend_owner decide_owner_governance
          create_managed_device approve_managed_device revoke_managed_device
          update_owner_identity
          list_accounts security_center revoke_root_session list_audit_events
          list_support_grants request_support_access activate_support_access revoke_support_access
          settings operations
        ].freeze

        STEP_UP_ACTIONS = {
          create_brand: "platform.brand.create",
          update_brand: "platform.brand.update",
          transition_brand: "platform.brand.status",
          create_owner: "platform.owner.create",
          invite_owner: "platform.owner.assignment_invitation.create",
          revoke_owner_invitation: "platform.owner.assignment_invitation.revoke",
          emergency_suspend_owner: "platform.owner.emergency_suspend",
          decide_owner_governance: "platform.owner.governance.decide",
          update_owner_identity: "platform.owner.identity.manage",
          revoke_root_session: "platform.root.session.revoke",
          request_support_access: "platform.support.request",
          activate_support_access: "platform.support.activate",
          revoke_support_access: "platform.support.revoke",
          create_managed_device: "platform.root.managed_device.register",
          approve_managed_device: "platform.root.managed_device.approve",
          revoke_managed_device: "platform.root.managed_device.revoke"
        }.freeze

        GOVERNANCE_OPERATIONS = %i[
          invite_owner revoke_owner_invitation emergency_suspend_owner decide_owner_governance
        ].freeze

        def initialize(workflow:, root_authorization:, owner_governance: nil, managed_device_governance: nil)
          @workflow = workflow
          @root_authorization = root_authorization
          @owner_governance = owner_governance
          @managed_device_governance = managed_device_governance
        end

        def call(operation:, context:, input: {})
          return ConsoleResult.failure("unsupported_operation") unless OPERATIONS.include?(operation)
          return ConsoleResult.failure("authentication_required") unless root_authorization.trusted?(context)

          action_code = STEP_UP_ACTIONS[operation]
          if action_code
            target_id = assurance_target(operation, input)
            unless root_authorization.step_up_satisfied?(context:, action_code:, target_id:)
              return ConsoleResult.failure("step_up_required")
            end
          end

          data = if GOVERNANCE_OPERATIONS.include?(operation)
            raise Errors::DependencyUnavailable unless owner_governance

            call_owner_governance(operation:, context:, input: input.freeze)
          elsif managed_device_operations.include?(operation)
            raise Errors::DependencyUnavailable unless managed_device_governance

            call_managed_device_governance(operation:, context:, input: input.freeze)
          else
            workflow.call(operation:, context:, input: input.freeze)
          end
          ConsoleResult.success(data)
        rescue Errors::NotFound
          ConsoleResult.failure("not_found")
        rescue Errors::Conflict
          ConsoleResult.failure(operation == :create_owner ? "id_taken" : "conflict")
        rescue Errors::DependencyUnavailable
          ConsoleResult.failure("dependency_unavailable")
        rescue Errors::InvalidInput, ArgumentError, KeyError, TypeError
          ConsoleResult.failure("invalid_input")
        end

        private

        attr_reader :workflow, :root_authorization, :owner_governance, :managed_device_governance

        def call_owner_governance(operation:, context:, input:)
          method_name = {
            invite_owner: :invite_owner,
            revoke_owner_invitation: :revoke_invitation,
            emergency_suspend_owner: :emergency_suspend,
            decide_owner_governance: :decide
          }.fetch(operation)
          owner_governance.public_send(method_name, context:, **input)
        end

        def managed_device_operations
          %i[create_managed_device approve_managed_device revoke_managed_device]
        end

        def call_managed_device_governance(operation:, context:, input:)
          method_name = {
            create_managed_device: :register,
            approve_managed_device: :approve,
            revoke_managed_device: :revoke
          }.fetch(operation)
          managed_device_governance.public_send(method_name, context:, **input)
        end

        def assurance_target(operation, input)
          return input[:id] if %i[update_brand transition_brand
            update_owner_identity revoke_root_session activate_support_access
            revoke_support_access].include?(operation)

          return input[:brand_id] if operation == :invite_owner
          return input[:invitation_id] if operation == :revoke_owner_invitation
          return input[:target_assignment_id] if operation == :emergency_suspend_owner
          return input[:proposal_id] if operation == :decide_owner_governance
          return input[:id] if %i[approve_managed_device revoke_managed_device].include?(operation)

          input[:brand_id] if %i[create_brand request_support_access].include?(operation)
        end
      end
    end
  end
end
