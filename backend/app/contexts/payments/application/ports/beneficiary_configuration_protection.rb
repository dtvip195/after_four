module Payments
  module Application
    module Ports
      module BeneficiaryConfigurationProtection
        class InvalidConfiguration < StandardError; end

        ProtectedValues = Data.define(
          :account_number_ciphertext, :account_number_digest,
          :account_number_last4, :qr_payload_ciphertext, :qr_payload_digest,
          :configuration_digest
        )

        def protect(**) = raise NotImplementedError
      end
    end
  end
end
