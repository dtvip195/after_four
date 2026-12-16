module Identity
  module Application
    module UseCases
      class OwnerAdministration
        OPERATIONS = %i[
          list_branch_onboarding configure_branch activate_branch suspend_branch
          integration_status growth_overview
          list_workforce invite_workforce
          list_bank_beneficiary_configurations configure_bank_beneficiary
          revoke_bank_beneficiary_configuration list_support_access approve_support_access
          revoke_support_access transition_workforce cancel_workforce_invitation
          create_workforce_delegation revoke_workforce_delegation issue_workforce_recovery
          list_governance_proposals create_governance_proposal
          decide_governance_proposal cancel_governance_departure
        ].freeze

        GOVERNANCE_OPERATIONS = %i[
          list_governance_proposals create_governance_proposal
          decide_governance_proposal cancel_governance_departure
        ].freeze

        def initialize(workflow:, governance: nil)
          @workflow = workflow
          @governance = governance
        end

        def call(operation:, context:, input: {})
          return OwnerAdministrationResult.failure("unsupported_operation") unless OPERATIONS.include?(operation)
          unless Contracts::TrustedOwnerContext.trusted?(context)
            return OwnerAdministrationResult.failure("authentication_required")
          end

          data = if GOVERNANCE_OPERATIONS.include?(operation)
            raise OwnerAdministrationErrors::DependencyUnavailable unless governance

            call_governance(operation:, context:, input: input.freeze)
          else
            workflow.call(operation:, context:, input: input.freeze)
          end
          OwnerAdministrationResult.success(data)
        rescue OwnerAdministrationErrors::NotFound
          OwnerAdministrationResult.failure("not_found")
        rescue OwnerAdministrationErrors::Conflict
          OwnerAdministrationResult.failure("conflict")
        rescue OwnerAdministrationErrors::DependencyUnavailable
          OwnerAdministrationResult.failure("dependency_unavailable")
        rescue OwnerAdministrationErrors::InvalidInput, ArgumentError, KeyError, TypeError
          OwnerAdministrationResult.failure("invalid_input")
        end

        private

        attr_reader :workflow, :governance

        def call_governance(operation:, context:, input:)
          method_name = {
            list_governance_proposals: :list,
            create_governance_proposal: :create_proposal,
            decide_governance_proposal: :decide,
            cancel_governance_departure: :cancel_departure
          }.fetch(operation)
          governance.public_send(method_name, context:, **input)
        end
      end
    end
  end
end
