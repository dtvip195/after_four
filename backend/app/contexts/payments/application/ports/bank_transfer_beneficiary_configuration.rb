module Payments
  module Application
    module Ports
      module BankTransferBeneficiaryConfiguration
        Configuration = Data.define(
          :bank_name, :account_holder, :account_number, :qr_payload,
          :configuration_version, :configuration_digest
        )

        class Result
          STATUSES = %i[configured unconfigured invalid].freeze
          attr_reader :status, :configuration

          class << self
            def configured(configuration) = new(status: :configured, configuration: configuration)
            def unconfigured = new(status: :unconfigured)
            def invalid = new(status: :invalid)
          end

          STATUSES.each { |candidate| define_method("#{candidate}?") { status == candidate } }

          private

          def initialize(status:, configuration: nil)
            @status = status
            @configuration = configuration
            freeze
          end
        end

        def fetch(**) = raise NotImplementedError
      end
    end
  end
end
