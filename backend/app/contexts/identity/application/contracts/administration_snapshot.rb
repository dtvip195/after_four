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

        Membership = Data.define(
          :id,
          :brand_id,
          :owner_identity,
          :status,
          :generation,
          :effective_from,
          :ended_at,
          :governance_policy_version,
          :invitation,
          :created_at
        )

        Invitation = Data.define(
          :id,
          :brand_id,
          :owner_identity_id,
          :email,
          :status,
          :token_generation,
          :expires_at,
          :created_at
        )

        InvitationExpiration = Data.define(
          :invitation_id,
          :brand_id,
          :owner_identity_id,
          :membership_id,
          :expired_at
        )

        RecoveryGrant = Data.define(:id, :owner_identity_id, :status, :expires_at, :created_at)

        Role = Data.define(
          :id,
          :role_code,
          :brand_id,
          :branch_id,
          :effective_from,
          :effective_until
        )

        WorkforceUser = Data.define(
          :id,
          :organization_id,
          :username,
          :email,
          :status,
          :roles,
          :updated_at
        )

        WorkforceTransition = Data.define(
          :user,
          :employee_ids,
          :approval_reference
        )

        WorkforceRecovery = Data.define(:user, :delivery_token)
        ProvisionedWorkforceIdentity = Data.define(:user, :role_assignment_id)
      end
    end
  end
end
