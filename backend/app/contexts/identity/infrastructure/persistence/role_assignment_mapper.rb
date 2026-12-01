module Identity
  module Infrastructure
    module Persistence
      module RoleAssignmentMapper
        module_function

        def to_domain(record)
          raise ArgumentError unless record.instance_of?(RoleAssignmentRecord)

          Domain::Entities::RoleAssignment.new(
            id: record.id,
            user_id: record.user_id,
            organization_id: record.organization_id,
            branch_id: record.branch_id,
            role_code: Domain::ValueObjects::RoleCode.resolve(record.role_code),
            effective_from: record.effective_from.to_time,
            effective_until: record.effective_end&.to_time
          )
        end
      end
    end
  end
end
