module Workforce
  module Application
    module Contracts
      module AccessAdministrationSnapshot
        Invitation = Data.define(
          :id,
          :brand_id,
          :organization_id,
          :branch_id,
          :role_code,
          :email,
          :username,
          :status,
          :expires_at,
          :accepted_at,
          :issued_by_user_id,
          :invitation_delegation_id,
          :invited_by_membership_id,
          :created_at
        )

        Delegation = Data.define(
          :id,
          :brand_id,
          :organization_id,
          :branch_id,
          :manager_user_id,
          :status,
          :granted_by_membership_id,
          :expires_at,
          :revoked_at,
          :created_at
        )
      end
    end
  end
end
