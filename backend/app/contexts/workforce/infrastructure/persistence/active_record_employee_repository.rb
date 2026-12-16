module Workforce
  module Infrastructure
    module Persistence
      class ActiveRecordEmployeeRepository
        include Application::Ports::EmployeeRepository

        def initialize(mapper: EmployeeMapper.new)
          @mapper = mapper
        end

        def add(employee)
          mapper.build_record(employee).save!
        rescue ActiveRecord::RecordNotUnique
          raise Application::Ports::EmployeeRepository::DuplicateEmployeeId
        end

        def find(brand_reference:, employee_id:)
          ensure_reference_types!(brand_reference, employee_id)
          record = EmployeeRecord.find_by(
            brand_id: brand_reference.to_s,
            id: employee_id.to_s
          )
          record && mapper.to_domain(record)
        end

        private

        attr_reader :mapper

        def ensure_reference_types!(brand_reference, employee_id)
          unless brand_reference.is_a?(Domain::ValueObjects::BrandReference)
            raise ArgumentError, "Brand reference must be BrandReference"
          end
          return if employee_id.is_a?(Domain::ValueObjects::EmployeeId)

          raise ArgumentError, "Employee ID must be EmployeeId"
        end
      end
    end
  end
end
