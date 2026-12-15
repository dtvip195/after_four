module Identity
  module Application
    module Contracts
      BrandAuthenticatedActor = Data.define(
        :user_id,
        :organization_id,
        :brand_id,
        :branch_id,
        :workforce_branch_membership_id,
        :session_id,
        :security_version
      )
    end
  end
end
