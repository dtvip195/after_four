module Identity
  module Infrastructure
    module Persistence
      class ActiveRecordAccessControlDirectory
        include Application::Ports::AccessControlDirectory

        def active_brand_for(owner_identity_id:)
          assignment = OwnerBrandAssignmentRecord.find_by(owner_identity_id:, status: "active")
          assignment && { brand_id: assignment.brand_id.to_s, assignment_id: assignment.id.to_s }.freeze
        end

        def accounts(brand_id:)
          UserRecord.where(brand_id:).order(:account_name).map { |user| account_snapshot(user) }.freeze
        end

        def account(brand_id:, user_id:)
          user = UserRecord.find_by(id: user_id, brand_id:)
          user && account_snapshot(user)
        end

        def workforce_authority_current?(user_id:, session_id:, security_version:, brand_id:,
          membership_id:)
          now = Time.current
          AuthenticationSessionRecord.where(
            id: session_id, user_id:, brand_id:,
            workforce_branch_membership_id: membership_id,
            security_version:, revoked_at: nil
          ).where("idle_expires_at > ? AND absolute_expires_at > ?", now, now).exists? &&
            UserRecord.exists?(
              id: user_id, brand_id:, status: "active", security_version:
            )
        end

        def owner_authority_current?(owner_identity_id:, session_id:, security_version:, brand_id:,
          owner_brand_assignment_id:, branch_id:)
          now = Time.current
          session = OwnerAuthenticationSessionRecord.where(
            id: session_id,
            owner_identity_id:,
            owner_brand_assignment_id:,
            brand_id:,
            selected_branch_id: branch_id,
            security_version:,
            revoked_at: nil
          ).where("idle_expires_at > ? AND absolute_expires_at > ?", now, now).exists?
          session && OwnerIdentityRecord.exists?(
            id: owner_identity_id, status: "active", security_version:
          ) && OwnerBrandAssignmentRecord.exists?(
            id: owner_brand_assignment_id,
            owner_identity_id:,
            brand_id:,
            status: "active"
          )
        end

        private

        def account_snapshot(user)
          {
            id: user.id.to_s,
            brand_id: user.brand_id.to_s,
            account_identifier: user.username,
            account_name: user.account_name,
            classification: user.classification,
            status: user.status
          }.freeze
        end
      end
    end
  end
end
