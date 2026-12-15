module Platform
  module Administration
    module Application
      class Console
        OPERATIONS = %i[
          overview list_brands show_brand create_brand update_brand transition_brand
          list_owners create_owner assign_owner_to_brand
          invite_initial_owner reissue_owner_invitation_token decide_owner_governance update_owner_identity
          issue_owner_recovery list_organizations create_organization
          transition_organization list_branches create_branch transition_branch
          list_accounts security_center revoke_root_session list_audit_events
          list_support_grants request_support_access activate_support_access revoke_support_access
          settings operations
        ].freeze

        STEP_UP_ACTIONS = {
          create_brand: "platform.brand.create",
          update_brand: "platform.brand.update",
          transition_brand: "platform.brand.status",
          create_owner: "platform.owner.create",
          assign_owner_to_brand: "platform.owner.brand_assignment.create",
          invite_initial_owner: "platform.owner.invite",
          reissue_owner_invitation_token: "platform.owner.invitation.reissue",
          decide_owner_governance: "platform.owner.governance.countersign",
          update_owner_identity: "platform.owner.identity.manage",
          issue_owner_recovery: "platform.owner.recovery.issue",
          create_organization: "platform.organization.create",
          transition_organization: "platform.organization.status",
          create_branch: "platform.branch.create",
          transition_branch: "platform.branch.status",
          revoke_root_session: "platform.root.session.revoke",
          request_support_access: "platform.support.request",
          activate_support_access: "platform.support.activate",
          revoke_support_access: "platform.support.revoke"
        }.freeze

        def initialize(repository:, root_authorization:)
          @repository = repository
          @root_authorization = root_authorization
        end

        def call(operation:, context:, input: {})
          return ConsoleResult.failure("unsupported_operation") unless OPERATIONS.include?(operation)
          return ConsoleResult.failure("authentication_required") unless root_authorization.trusted?(context)

          action_code = STEP_UP_ACTIONS[operation]
          if action_code
            target_id = assurance_target(operation, input)
            if operation == :reissue_owner_invitation_token
              reference = root_authorization.step_up_reference(context:, action_code:, target_id:)
              return ConsoleResult.failure("step_up_required") unless reference

              input = input.merge(step_up_assurance_reference: reference)
            elsif !root_authorization.step_up_satisfied?(context:, action_code:, target_id:)
              return ConsoleResult.failure("step_up_required")
            end
          end

          ConsoleResult.success(repository.call(operation:, context:, input: input.freeze))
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

        attr_reader :repository, :root_authorization

        def assurance_target(operation, input)
          return input[:id] if %i[update_brand transition_brand assign_owner_to_brand reissue_owner_invitation_token decide_owner_governance
            update_owner_identity issue_owner_recovery
            transition_organization transition_branch revoke_root_session activate_support_access
            revoke_support_access].include?(operation)

          input[:brand_id] if %i[invite_initial_owner create_organization create_branch
            request_support_access].include?(operation)
        end
      end
    end
  end
end
