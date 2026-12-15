module Identity
  module Application
    module Contracts
      SessionDetails = Data.define(
        :user_id,
        :organization_id,
        :brand_id,
        :branch_id,
        :workforce_branch_membership_id
      )
    end
  end
end
