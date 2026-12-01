module Workforce
  module Application
    module UseCases
      class CreateEmployeeBranchAssignment
        include AuthorizationGuard

        Result = Data.define(:assignment)

        def initialize(employee_repository:, assignment_repository:)
          @employee_repository = employee_repository
          @assignment_repository = assignment_repository
        end

        def call(
          authorization:,
          assignment_id:,
          brand_reference:,
          employee_id:,
          branch_reference:,
          assignment_kind:,
          effective_from:,
          effective_until:,
          reason:
        )
          authorization = require_authorization!(authorization, :assignment_create)
          employee_id = normalize(employee_id, Domain::ValueObjects::EmployeeId)
          ensure_employee!(authorization.organization_reference, employee_id)

          assignment = Domain::Aggregates::EmployeeBranchAssignment.create(
            id: normalize(assignment_id, Domain::ValueObjects::EmployeeBranchAssignmentId),
            organization_reference: authorization.organization_reference,
            brand_reference: normalize(brand_reference, Domain::ValueObjects::BrandReference),
            employee_id: employee_id,
            branch_reference: normalize(branch_reference, Domain::ValueObjects::BranchReference),
            assignment_kind: assignment_kind,
            effective_from: effective_from,
            effective_until: effective_until,
            reason: reason,
            owner_approval_reference: authorization.owner_approval_reference,
            approved_by_actor_reference: authorization.approving_actor_reference,
            recorded_at: authorization.authorized_at
          )
          assignment_repository.transaction { assignment_repository.add(assignment) }
          Result.new(assignment: assignment)
        end

        private

        attr_reader :employee_repository, :assignment_repository

        def ensure_employee!(organization_reference, employee_id)
          return if employee_repository.find(
            organization_reference: organization_reference,
            employee_id: employee_id
          )

          raise Ports::EmployeeBranchAssignmentRepository::ScopeMismatch
        end

        def normalize(value, type)
          return value if value.instance_of?(type)

          type.new(value)
        end
      end
    end
  end
end
