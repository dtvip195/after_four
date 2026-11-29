module Identity
  module Infrastructure
    module Adapters
      class WorkforceEmployeeBranchScopeAdapter
        include Application::Ports::EmployeeBranchScope

        IdentityContracts = Application::Contracts
        IdentityResult = Application::Ports::EmployeeBranchScope::Result
        WorkforceContracts = Workforce::Application::Contracts
        WorkforceValues = Workforce::Domain::ValueObjects

        def initialize(workforce_query:)
          @workforce_query = workforce_query
        end

        def call(employee_id:, organization_id:, branch_id:, evaluated_at:)
          workforce_result = workforce_query.call(
            organization_reference: WorkforceValues::OrganizationReference.new(organization_id),
            employee_id: WorkforceValues::EmployeeId.new(employee_id),
            branch_reference: WorkforceValues::BranchReference.new(branch_id),
            evaluated_at: evaluated_at
          )
          map_result(workforce_result, employee_id, organization_id, branch_id)
        rescue ArgumentError
          IdentityResult.inconsistent
        rescue StandardError
          raise Application::Errors::UnexpectedFailure,
            Application::Errors::UnexpectedFailure::MESSAGE,
            [],
            cause: nil
        end

        private

        attr_reader :workforce_query

        def map_result(result, employee_id, organization_id, branch_id)
          unless result.is_a?(WorkforceContracts::ResolveEffectiveEmployeeBranchAccessResult)
            return IdentityResult.inconsistent
          end

          return map_effective(result.access, employee_id, organization_id, branch_id) if result.effective?
          return IdentityResult.not_effective if result.not_effective?
          return IdentityResult.inconsistent if result.invalid? || result.inconsistent?
          return map_unavailable(result.failure_reference) if result.unavailable?

          IdentityResult.inconsistent
        end

        def map_effective(access, employee_id, organization_id, branch_id)
          return IdentityResult.inconsistent unless access.is_a?(WorkforceContracts::EffectiveEmployeeBranchAccess)
          return IdentityResult.inconsistent unless access.employee_id.to_s == employee_id
          return IdentityResult.inconsistent unless access.organization_reference.to_s == organization_id
          return IdentityResult.inconsistent unless access.branch_reference.to_s == branch_id

          evidence = IdentityContracts::EmployeeBranchScopeEvidence.new(
            employee_id: employee_id,
            organization_id: IdentityContracts::IdentityOrganizationReference.new(organization_id),
            branch_id: IdentityContracts::IdentityBranchReference.new(branch_id),
            assignment_reference: IdentityContracts::SafeFailureReference.new(access.assignment_id.to_s)
          )
          IdentityResult.effective(evidence)
        rescue ArgumentError
          IdentityResult.inconsistent
        end

        def map_unavailable(reference)
          return IdentityResult.inconsistent unless IdentityContracts::SafeFailureReference.valid_value?(reference)

          IdentityResult.unavailable(IdentityContracts::SafeFailureReference.new(reference))
        end
      end
    end
  end
end
