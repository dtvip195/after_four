module Identity
  module Application
    module Ports
      module PrivilegedIdentityAdministration
        def platform_counts(organization_ids:)
          raise NotImplementedError
        end

        def owner_memberships(brand_id: nil, owner_identity_id: nil, statuses: nil, limit: 300)
          raise NotImplementedError
        end

        def owner_identity(id:, lock: false)
          raise NotImplementedError
        end

        def owner_identity_by_email(email:)
          raise NotImplementedError
        end

        def create_owner_identity(email:, display_name:, status:)
          raise NotImplementedError
        end

        def update_owner_identity(id:, attributes:)
          raise NotImplementedError
        end

        def revoke_owner_access(id:, reason:, now:)
          raise NotImplementedError
        end

        def owner_has_active_membership?(owner_identity_id:)
          raise NotImplementedError
        end

        def revoke_ready_recovery_grants(owner_identity_id:, now:)
          raise NotImplementedError
        end

        def create_owner_recovery_grant(owner_identity_id:, root_identity_id:, reason:,
          token_digest:, expires_at:)
          raise NotImplementedError
        end

        def initial_membership_exists?(brand_id:)
          raise NotImplementedError
        end

        def create_initial_invitation_and_membership(brand_id:, owner_identity_id:, email:,
          token_digest:, root_identity_id:, policy_version:, expires_at:)
          raise NotImplementedError
        end

        def reissue_owner_invitation_token(invitation_id:, expected_brand_id:,
          expected_owner_identity_id:, token_digest:, now:)
          raise NotImplementedError
        end

        def expire_owner_invitations(now:, limit: 200, brand_id: nil, owner_identity_id: nil)
          raise NotImplementedError
        end

        def owner_credentials(owner_identity_id:)
          raise NotImplementedError
        end

        def workforce_users(organization_ids:, status: nil, limit: 500)
          raise NotImplementedError
        end

        def root_security(root_identity_id:)
          raise NotImplementedError
        end

        def revoke_root_session(root_identity_id:, session_id:, reason:, now:)
          raise NotImplementedError
        end

        def active_root_session_count(now:)
          raise NotImplementedError
        end

        def pending_owner_invitation_count
          raise NotImplementedError
        end

        def active_owner_recipients(brand_id:)
          raise NotImplementedError
        end

        def owner_recipients_for_memberships(membership_ids:, target_owner_identity_id: nil)
          raise NotImplementedError
        end
      end
    end
  end
end
