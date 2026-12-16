module Platform
  module Administration
    module Application
      module Contracts
        OwnerIdentitySnapshot = Data.define(
          :id, :owner_code, :email, :display_name, :status,
          :activated_at, :suspended_at, :revoked_at, :assignment
        )
      end
    end
  end
end
