module Platform
  module AuditEvidence
    module Infrastructure
      class PosPaymentRegistrationRegistry
        include Application::Ports::RegistrationRegistry

        REGISTRATIONS = PosPaymentRegistrations::REGISTRATIONS.transform_values do |attributes|
          Domain::Registration.new(**attributes)
        end.merge(
          bank_settlement_confirmed: Domain::Registration.new(
            **PosPaymentBankSettlementRegistration::REGISTRATION
          )
        ).freeze

        def fetch(producer_operation)
          REGISTRATIONS[producer_operation]
        end
      end
    end
  end
end
