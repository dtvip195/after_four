module Identity
  module Application
    module Contracts
      module AdministrationSnapshot
        Root = Data.define(
          :id,
          :email,
          :display_name,
          :status,
          :activated_at,
          :security_version
        )

        Credential = Data.define(
          :id,
          :nickname,
          :authenticator_attachment,
          :transports,
          :backup_eligible,
          :backed_up,
          :last_used_at,
          :revoked_at,
          :created_at
        )

        Session = Data.define(
          :id,
          :client_label,
          :authenticated_at,
          :last_seen_at,
          :idle_expires_at,
          :absolute_expires_at,
          :revoked_at,
          :revocation_reason
        )

        Owner = Data.define(
          :id,
          :email,
          :display_name,
          :status,
          :activated_at,
          :suspended_at,
          :revoked_at
        )

        OwnerBrandAssignment = Data.define(:id, :owner_identity_id, :brand_id)

        Membership = Data.define(
          :id,
          :brand_id,
          :branch_id,
          :permission_profile_revision_id,
          :permission_profile_name,
          :permission_profile_version,
          :status,
          :assigned_at,
          :ended_at
        )

        WorkforceUser = Data.define(
          :id,
          :brand_id,
          :username,
          :email,
          :status,
          :memberships,
          :updated_at
        )

        WorkforceTransition = Data.define(
          :user,
          :employee_ids,
          :approval_reference
        )

        WorkforceRecovery = Data.define(:user, :delivery_token)
        ProvisionedWorkforceIdentity = Data.define(:user, :membership_id)
      end
    end
  end
end
