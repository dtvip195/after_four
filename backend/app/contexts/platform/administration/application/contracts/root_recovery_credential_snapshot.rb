module Platform
  module Administration
    module Application
      module Contracts
        RootRecoveryCredentialSnapshot = Data.define(
          :purpose, :status, :last_used_at, :revoked_at, :created_at
        )
      end
    end
  end
end
