require "json"
require "digest"

module Payments
  module Infrastructure
    module Adapters
      class EnvironmentBankTransferBeneficiaryConfiguration
        include Application::Ports::BankTransferBeneficiaryConfiguration

        ENVIRONMENT_KEY = "AFTER_FOUR_BANK_TRANSFER_BENEFICIARIES_JSON".freeze
        MAXIMUM_BYTES = 16_384
        REQUIRED_KEYS = %w[account_holder account_number bank_name].freeze
        Result = Application::Ports::BankTransferBeneficiaryConfiguration::Result
        Configuration = Application::Ports::BankTransferBeneficiaryConfiguration::Configuration

        def initialize(environment: ENV)
          @environment = environment
        end

        def fetch(branch_reference:)
          raw = environment[ENVIRONMENT_KEY]
          return Result.unconfigured if raw.nil? || raw.empty?
          return Result.invalid unless raw.bytesize <= MAXIMUM_BYTES

          document = JSON.parse(raw)
          return Result.invalid unless document.is_a?(Hash)

          entry = document[branch_reference.value]
          return Result.unconfigured if entry.nil?
          return Result.invalid unless entry.is_a?(Hash) && entry.keys.sort == REQUIRED_KEYS

          values = REQUIRED_KEYS.to_h { |key| [ key, canonical_text(entry[key], maximum_for(key)) ] }
          return Result.invalid if values.value?(nil)

          canonical = JSON.generate(
            "branch_reference" => branch_reference.value,
            "bank_name" => values.fetch("bank_name"),
            "account_holder" => values.fetch("account_holder"),
            "account_number" => values.fetch("account_number")
          )
          Result.configured(
            Configuration.new(
              bank_name: values.fetch("bank_name"),
              account_holder: values.fetch("account_holder"),
              account_number: values.fetch("account_number"),
              qr_payload: nil,
              configuration_version: 1,
              configuration_digest: Digest::SHA256.hexdigest(canonical)
            )
          )
        rescue JSON::ParserError, EncodingError
          Result.invalid
        end

        private

        attr_reader :environment

        def canonical_text(value, maximum)
          return unless value.is_a?(String) && value.length.between?(1, maximum)
          return unless value == value.strip && !value.match?(/[[:cntrl:]]/)

          value.freeze
        end

        def maximum_for(key)
          key == "account_number" ? 64 : 160
        end
      end
    end
  end
end
