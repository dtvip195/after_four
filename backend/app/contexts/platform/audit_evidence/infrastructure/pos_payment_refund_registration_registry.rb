module Platform
  module AuditEvidence
    module Infrastructure
      class PosPaymentRefundRegistrationRegistry
        def initialize
          @registrations = PosPaymentRefundRegistrations::REGISTRATIONS.transform_values do |attributes|
            Domain::Registration.new(**attributes)
          end.freeze
        end

        def fetch(operation)
          registrations.fetch(operation)
        rescue KeyError
          raise Application::Errors::RegistrationMissing
        end

        private

        attr_reader :registrations
      end
    end
  end
end
