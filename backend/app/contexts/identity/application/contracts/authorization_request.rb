module Identity
  module Application
    module Contracts
      AuthorizationRequest = Data.define(
        :capability,
        :brand_id,
        :branch_id,
        :resource_owner_user_id,
        :resource_session_id
      )
    end
  end
end
