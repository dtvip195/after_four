module Workforce
  module Application
    module Contracts
      module AccessAdministrationSnapshot
        Invitation = Data.define(
          :id,
          :brand_id,
          :branch_id,
          :classification,
          :permission_profile_revision_id,
          :email,
          :username,
          :status,
          :expires_at,
          :accepted_at,
          :issued_by_user_id,
          :invitation_delegation_id,
          :invited_by_owner_brand_assignment_id,
          :created_at
        )

        Delegation = Data.define(
          :id,
          :brand_id,
          :branch_id,
          :manager_user_id,
          :permission_profile_revision_id,
          :status,
          :granted_by_owner_brand_assignment_id,
          :expires_at,
          :revoked_at,
          :created_at
        )
      end
    end
  end
end
