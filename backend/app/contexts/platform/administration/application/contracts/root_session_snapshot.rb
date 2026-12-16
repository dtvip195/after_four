module Platform
  module Administration
    module Application
      module Contracts
        RootSessionSnapshot = Data.define(
          :id, :authenticated_at, :last_seen_at, :idle_expires_at,
          :absolute_expires_at, :revoked_at, :revocation_reason
        )
      end
    end
  end
end
