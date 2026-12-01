module Workforce
  module Application
    module UseCases
      class CreateEmployee
        include AuthorizationGuard

        Result = Data.define(:employee, :replayed)

        def initialize(employee_repository:)
          @employee_repository = employee_repository
        end

        def call(authorization:, employee_id:)
          authorization = require_authorization!(authorization, :employee_create)
          employee_id = normalize(employee_id, Domain::ValueObjects::EmployeeId)
          existing = employee_repository.find(
            organization_reference: authorization.organization_reference,
            employee_id: employee_id
          )
          return Result.new(employee: existing, replayed: true) if existing

          employee = Domain::Aggregates::Employee.create_identity(
            id: employee_id,
            organization_reference: authorization.organization_reference
          )
          employee_repository.add(employee)
          Result.new(employee: employee, replayed: false)
        rescue Ports::EmployeeRepository::DuplicateEmployeeId
          existing = employee_repository.find(
            organization_reference: authorization.organization_reference,
            employee_id: employee_id
          )
          raise unless existing

          Result.new(employee: existing, replayed: true)
        end

        private

        attr_reader :employee_repository

        def normalize(value, type)
          return value if value.instance_of?(type)

          type.new(value)
        end
      end
    end
  end
end
