module Workforce
  module Application
    module UseCases
      class SupersedeEmployeeBranchAssignment
        include AuthorizationGuard

        Result = Data.define(:predecessor, :successor)

        def initialize(assignment_repository:)
          @assignment_repository = assignment_repository
        end

        def call(
          authorization:,
          assignment_id:,
          successor_id:,
          brand_reference:,
          branch_reference:,
          assignment_kind:,
          effective_from:,
          effective_until:,
          reason:
        )
          authorization = require_authorization!(authorization, :assignment_supersede)
          assignment_id = normalize(assignment_id, Domain::ValueObjects::EmployeeBranchAssignmentId)
          predecessor = nil
          successor = nil

          assignment_repository.transaction do
            current = assignment_repository.lock(
              organization_reference: authorization.organization_reference,
              assignment_id: assignment_id
            )
            predecessor, successor = current.supersede_with(
              successor_id: normalize(successor_id, Domain::ValueObjects::EmployeeBranchAssignmentId),
              brand_reference: normalize(brand_reference, Domain::ValueObjects::BrandReference),
              branch_reference: normalize(branch_reference, Domain::ValueObjects::BranchReference),
              assignment_kind: assignment_kind,
              effective_from: effective_from,
              effective_until: effective_until,
              reason: reason,
              owner_approval_reference: authorization.owner_approval_reference,
              approved_by_actor_reference: authorization.approving_actor_reference,
              recorded_at: authorization.authorized_at
            )
            assignment_repository.supersede(predecessor: predecessor, successor: successor)
          end
          Result.new(predecessor: predecessor, successor: successor)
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
