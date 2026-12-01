module Workforce
  module Infrastructure
    module Persistence
      class EmployeeBranchAssignmentMapper
        class InvalidPersistedState < StandardError; end

        def build_record(assignment)
          EmployeeBranchAssignmentRecord.new(attributes(assignment))
        end

        def apply_lifecycle(assignment, record)
          record.assign_attributes(
            terminated_at: assignment.terminated_at,
            termination_approval_reference: assignment.termination_approval_reference&.to_s,
            ended_by_actor_reference: assignment.ended_by_actor_reference&.to_s,
            superseded_by_assignment_id: assignment.superseded_by_assignment_id&.to_s,
            superseded_at: assignment.superseded_at,
            updated_at: assignment.updated_at
          )
          record
        end

        def to_domain(record)
          Domain::Aggregates::EmployeeBranchAssignment.reconstitute(
            id: Domain::ValueObjects::EmployeeBranchAssignmentId.new(record.id),
            organization_reference: Domain::ValueObjects::OrganizationReference.new(record.organization_id),
            brand_reference: Domain::ValueObjects::BrandReference.new(record.brand_id),
            employee_id: Domain::ValueObjects::EmployeeId.new(record.employee_id),
            branch_reference: Domain::ValueObjects::BranchReference.new(record.branch_id),
            assignment_kind: assignment_kind(record.assignment_kind),
            effective_from: utc_time(record.effective_from),
            effective_until: optional_utc_time(record.effective_until),
            terminated_at: optional_utc_time(record.terminated_at),
            reason: record.reason,
            owner_approval_reference: Domain::ValueObjects::OwnerApprovalReference.new(record.owner_approval_reference),
            approved_by_actor_reference: Domain::ValueObjects::ApprovingActorReference.new(record.approved_by_actor_reference),
            termination_approval_reference: optional_owner_reference(record.termination_approval_reference),
            ended_by_actor_reference: optional_actor_reference(record.ended_by_actor_reference),
            supersession_generation: record.supersession_generation,
            superseded_by_assignment_id: optional_assignment_id(record.superseded_by_assignment_id),
            superseded_at: optional_utc_time(record.superseded_at),
            lock_version: record.lock_version,
            created_at: utc_time(record.created_at),
            updated_at: utc_time(record.updated_at)
          )
        rescue ArgumentError, TypeError, ActiveModel::MissingAttributeError => error
          raise InvalidPersistedState, error.message
        end

        private

        def utc_time(value)
          converted = value.respond_to?(:to_time) ? value.to_time.utc : value
          raise ArgumentError, "persisted timestamp is invalid" unless converted.instance_of?(Time) && converted.utc?

          converted
        end

        def optional_utc_time(value)
          value.nil? ? nil : utc_time(value)
        end

        def attributes(assignment)
          {
            id: assignment.id.to_s,
            organization_id: assignment.organization_reference.to_s,
            brand_id: assignment.brand_reference.to_s,
            employee_id: assignment.employee_id.to_s,
            branch_id: assignment.branch_reference.to_s,
            assignment_kind: assignment.assignment_kind.to_s,
            effective_from: assignment.effective_from,
            effective_until: assignment.effective_until,
            terminated_at: assignment.terminated_at,
            reason: assignment.reason,
            owner_approval_reference: assignment.owner_approval_reference.to_s,
            approved_by_actor_reference: assignment.approved_by_actor_reference.to_s,
            termination_approval_reference: assignment.termination_approval_reference&.to_s,
            ended_by_actor_reference: assignment.ended_by_actor_reference&.to_s,
            supersession_generation: assignment.supersession_generation,
            superseded_by_assignment_id: assignment.superseded_by_assignment_id&.to_s,
            superseded_at: assignment.superseded_at,
            lock_version: assignment.lock_version,
            created_at: assignment.created_at,
            updated_at: assignment.updated_at
          }
        end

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
