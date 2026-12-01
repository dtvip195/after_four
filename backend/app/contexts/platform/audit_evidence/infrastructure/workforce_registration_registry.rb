module Platform
  module AuditEvidence
    module Infrastructure
      class WorkforceRegistrationRegistry
        include Application::Ports::RegistrationRegistry

        EMPLOYEE_CREATE_OPERATION = :workforce_employee_create
        EMPLOYEE_CREATED_REGISTRATION = Domain::Registration.new(
          **WorkforceEmployeeCreatedRegistration::REGISTRATION_ATTRIBUTES
        )

        def fetch(producer_operation)
          EMPLOYEE_CREATED_REGISTRATION if producer_operation == EMPLOYEE_CREATE_OPERATION
        end
      end
    end
  end
end
