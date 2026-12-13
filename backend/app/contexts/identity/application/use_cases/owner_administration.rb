module Identity
  module Application
    module UseCases
      class OwnerAdministration
        OPERATIONS = %i[
          dashboard list_organizations create_organization list_branches create_branch
          list_branch_onboarding configure_branch activate_branch suspend_branch
          integration_status growth_overview
          list_workforce invite_workforce invite_owner_workforce
          list_bank_beneficiary_configurations configure_bank_beneficiary
          revoke_bank_beneficiary_configuration list_governance_proposals create_governance_proposal
          decide_governance_proposal cancel_governance_proposal list_support_access approve_support_access
          revoke_support_access transition_workforce cancel_workforce_invitation
          create_workforce_delegation revoke_workforce_delegation issue_workforce_recovery
        ].freeze

        def initialize(repository:)
          @repository = repository
        end

        def call(operation:, context:, input: {})
          return OwnerAdministrationResult.failure("unsupported_operation") unless OPERATIONS.include?(operation)
          unless Contracts::TrustedOwnerContext.trusted?(context)
            return OwnerAdministrationResult.failure("authentication_required")
          end

          OwnerAdministrationResult.success(repository.call(operation:, context:, input: input.freeze))
        rescue OwnerAdministrationErrors::NotFound
          OwnerAdministrationResult.failure("not_found")
        rescue OwnerAdministrationErrors::Conflict
          OwnerAdministrationResult.failure("conflict")
        rescue OwnerAdministrationErrors::DependencyUnavailable
          OwnerAdministrationResult.failure("dependency_unavailable")
        rescue OwnerAdministrationErrors::FinalOwnerContinuityRequired
          OwnerAdministrationResult.failure("final_owner_continuity_required")
        rescue OwnerAdministrationErrors::InvalidInput, ArgumentError, KeyError, TypeError
          OwnerAdministrationResult.failure("invalid_input")
        end

        private

        attr_reader :repository
      end
    end
  end
end
