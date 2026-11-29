module Workforce
  module Infrastructure
    module Persistence
      class EmployeeBranchAssignmentMapper
        class InvalidPersistedState < StandardError; end

        def to_domain(record)
          Domain::Aggregates::EmployeeBranchAssignment.reconstitute(
            id: Domain::ValueObjects::EmployeeBranchAssignmentId.new(record.id),
            organization_reference: Domain::ValueObjects::OrganizationReference.new(record.organization_id),
            brand_reference: Domain::ValueObjects::BrandReference.new(record.brand_id),
            employee_id: Domain::ValueObjects::EmployeeId.new(record.employee_id),
            branch_reference: Domain::ValueObjects::BranchReference.new(record.branch_id),
            assignment_kind: assignment_kind(record.assignment_kind),
            effective_from: record.effective_from,
            effective_until: record.effective_until,
            terminated_at: record.terminated_at,
            reason: record.reason,
            owner_approval_reference: Domain::ValueObjects::OwnerApprovalReference.new(record.owner_approval_reference),
            approved_by_actor_reference: Domain::ValueObjects::ApprovingActorReference.new(record.approved_by_actor_reference),
            termination_approval_reference: optional_owner_reference(record.termination_approval_reference),
            ended_by_actor_reference: optional_actor_reference(record.ended_by_actor_reference),
            supersession_generation: record.supersession_generation,
            superseded_by_assignment_id: optional_assignment_id(record.superseded_by_assignment_id),
            superseded_at: record.superseded_at,
            lock_version: record.lock_version,
            created_at: record.created_at,
            updated_at: record.updated_at
          )
        rescue ArgumentError, TypeError, ActiveModel::MissingAttributeError => error
          raise InvalidPersistedState, error.message
        end

        private

        def assignment_kind(value)
          return :primary if value == "primary"
          return :temporary if value == "temporary"

          raise ArgumentError, "persisted assignment kind is invalid"
        end

        def optional_owner_reference(value)
          value.nil? ? nil : Domain::ValueObjects::OwnerApprovalReference.new(value)
        end

        def optional_actor_reference(value)
          value.nil? ? nil : Domain::ValueObjects::ApprovingActorReference.new(value)
        end

        def optional_assignment_id(value)
          value.nil? ? nil : Domain::ValueObjects::EmployeeBranchAssignmentId.new(value)
        end
      end
    end
  end
end
