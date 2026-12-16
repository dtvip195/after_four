module Identity
  module Application
    module Contracts
      IntegrationConfigurationSnapshot = Data.define(
        :provider,
        :delivery_enabled,
        :process_role,
        :api_key_present,
        :api_key_observation,
        :webhook_signing_secret_present,
        :webhook_secret_observation,
        :sender_address_present,
        :provider_domain_verification,
        :runtime_configuration_valid
      )
    end
  end
end
