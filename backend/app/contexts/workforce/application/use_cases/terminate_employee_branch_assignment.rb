module Workforce
  module Application
    module UseCases
      class TerminateEmployeeBranchAssignment
        include AuthorizationGuard

        Result = Data.define(:assignment)

        def initialize(assignment_repository:)
          @assignment_repository = assignment_repository
        end

        def call(authorization:, assignment_id:)
          authorization = require_authorization!(authorization, :assignment_terminate)
          assignment_id = normalize(assignment_id, Domain::ValueObjects::EmployeeBranchAssignmentId)
          terminated = nil

          assignment_repository.transaction do
            assignment = assignment_repository.lock(
              organization_reference: authorization.organization_reference,
              assignment_id: assignment_id
            )
            terminated = assignment.terminate(
              approval_reference: authorization.owner_approval_reference,
              ended_by_actor_reference: authorization.approving_actor_reference,
              recorded_at: authorization.authorized_at
            )
            assignment_repository.save(terminated)
          end
          Result.new(assignment: terminated)
        end

        private

        attr_reader :assignment_repository

        def normalize(value, type)
          return value if value.instance_of?(type)

          type.new(value)
        end
      end
    end
  end
end
