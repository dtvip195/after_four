module Payments
  module Infrastructure
    module Adapters
      class ActiveRecordBankTransferBeneficiaryConfiguration
        include Application::Ports::BankTransferBeneficiaryConfiguration

        Record = Infrastructure::Persistence::BankTransferBeneficiaryConfigurationRecord
        Result = Application::Ports::BankTransferBeneficiaryConfiguration::Result
        Configuration = Application::Ports::BankTransferBeneficiaryConfiguration::Configuration

        def initialize(security: nil, clock: -> { Time.current })
          @security = security
          @clock = clock
        end

        def fetch(branch_reference:)
          record = Record.find_by(
            branch_id: branch_reference.value,
            status: "active",
            effective_from: ..clock.call
          )
          return Result.unconfigured unless record

          Result.configured(Configuration.new(
            bank_name: record.bank_name,
            account_holder: record.account_holder,
            account_number: security.decrypt(
              record.account_number_ciphertext, purpose: "account:#{record.id}"
            ),
            qr_payload: record.qr_payload_ciphertext && security.decrypt(
              record.qr_payload_ciphertext, purpose: "qr:#{record.id}"
            ),
            configuration_version: record.version,
            configuration_digest: record.configuration_digest
          ))
        rescue BankTransferBeneficiarySecurity::InvalidConfiguration,
          ActiveRecord::ActiveRecordError
          Result.invalid
        end

        def history_exists?(branch_reference:)
          Record.where(branch_id: branch_reference.value).exists?
        rescue ActiveRecord::ActiveRecordError
          true
        end

        private

        attr_reader :clock

        def security
          @security ||= BankTransferBeneficiarySecurity.new
        end
      end
    end
  end
end
