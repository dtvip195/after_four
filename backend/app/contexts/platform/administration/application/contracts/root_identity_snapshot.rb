module Platform
  module Administration
    module Application
      module Contracts
        RootIdentitySnapshot = Data.define(
          :id, :account_identifier, :display_name, :status, :activated_at,
          :security_version, :authentication_policy_version, :totp_confirmed_at,
          :recovery_credentials, :sessions
        )
      end
    end
  end
end
