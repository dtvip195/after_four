module Identity
  module Infrastructure
    module Persistence
      module UserEmployeeLinkMapper
        module_function

        def to_domain(record)
          raise ArgumentError unless record.instance_of?(UserEmployeeLinkRecord)

          Domain::Entities::UserEmployeeLink.new(
            id: record.id,
            user_id: record.user_id,
            employee_id: record.employee_id,
            organization_id: record.organization_id,
            effective_from: record.effective_from.to_time,
            effective_until: record.effective_end&.to_time
          )
        end
      end
    end
  end
end
