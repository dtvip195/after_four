module Platform
  module AuditEvidence
    module Infrastructure
      class WorkforceRegistrationRegistry
        include Application::Ports::RegistrationRegistry

        EMPLOYEE_CREATE_OPERATION = :workforce_employee_create
        EMPLOYEE_CREATED_REGISTRATION = Domain::Registration.new(
          registration_id: "a4000000-0000-4000-8000-000000000001",
          failure_class: "security_critical",
          producer_key: "workforce.employee_administration",
          event_type: "workforce.employee.created",
          event_version: 1
        )

        def fetch(producer_operation)
          EMPLOYEE_CREATED_REGISTRATION if producer_operation == EMPLOYEE_CREATE_OPERATION
        end
      end
    end
  end
end
