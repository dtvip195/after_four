module Platform
  module AuditEvidence
    module Infrastructure
      class CatalogRegistrationRegistry
        include Application::Ports::RegistrationRegistry

        REGISTRATIONS = CatalogCommercialRegistrations::REGISTRATIONS.transform_values do |attributes|
          Domain::Registration.new(**attributes)
        end.freeze

        def fetch(producer_operation)
          REGISTRATIONS[producer_operation]
        end
      end
    end
  end
end
