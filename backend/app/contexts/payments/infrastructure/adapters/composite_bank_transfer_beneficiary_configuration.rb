module Payments
  module Infrastructure
    module Adapters
      class CompositeBankTransferBeneficiaryConfiguration
        include Application::Ports::BankTransferBeneficiaryConfiguration

        def initialize(
          persisted: ActiveRecordBankTransferBeneficiaryConfiguration.new,
          legacy_environment: EnvironmentBankTransferBeneficiaryConfiguration.new
        )
          @persisted = persisted
          @legacy_environment = legacy_environment
        end

        def fetch(branch_reference:)
          result = persisted.fetch(branch_reference:)
          return result unless result.unconfigured?
          return result if persisted.history_exists?(branch_reference:)

          legacy_environment.fetch(branch_reference:)
        end

        private

        attr_reader :persisted, :legacy_environment
      end
    end
  end
end
