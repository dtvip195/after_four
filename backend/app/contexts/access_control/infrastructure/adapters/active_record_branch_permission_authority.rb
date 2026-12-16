module AccessControl
  module Infrastructure
    module Adapters
      class ActiveRecordBranchPermissionAuthority
        include Application::Ports::BranchPermissionAuthority

        Membership = Persistence::WorkforceBranchMembershipRecord
        Session = Identity::Infrastructure::Persistence::AuthenticationSessionRecord
        User = Identity::Infrastructure::Persistence::UserRecord
        Grant = Persistence::PermissionGrantRecord
        ReportGrant = Persistence::ReportPermissionGrantRecord
        REPORT_DIMENSIONS = {
          "pos.reporting.daily_close.read" => %w[sales daily],
          "pos.reporting.daily_close.prepare" => %w[sales daily],
          "pos.reporting.daily_close.finalize" => %w[sales daily],
          "pos.inventory.cost.read" => %w[inventory_cost custom]
        }.freeze

        def resolve(user_id:, session_id:, security_version:, brand_id:, membership_id:,
          branch_id:, capability_code:)
          session = Session.find_by(
            id: session_id,
            user_id:,
            brand_id:,
            workforce_branch_membership_id: membership_id,
            security_version:,
            revoked_at: nil
          )
          return unless session && session.idle_expires_at > Time.current &&
            session.absolute_expires_at > Time.current

          user = User.find_by(
            id: user_id,
            brand_id:,
            status: "active",
            security_version:
          )
          return unless user

          membership = Membership.includes(
            :branch,
            permission_profile_revision: :permission_profile
          ).find_by(
            id: membership_id,
            user_id:,
            brand_id:,
            branch_id:,
            status: "active"
          )
          return unless membership&.branch&.platform_status == "active"

          revision = membership.permission_profile_revision
          profile = revision.permission_profile
          return unless %w[published superseded].include?(revision.status)
          return unless profile.status == "active"
          return unless Grant.exists?(
            permission_profile_revision_id: revision.id,
            capability_code:
          )
          return unless report_dimension_allowed?(revision.id, capability_code)

          granted_capabilities = Grant.where(permission_profile_revision_id: revision.id)
            .order(:capability_code)
            .pluck(:capability_code)

          {
            brand_id: membership.branch.brand_id,
            branch_id: membership.branch_id,
            membership_id: membership.id,
            classification: user.classification,
            granted_capabilities:
          }.freeze
        end

        private

        def report_dimension_allowed?(revision_id, capability_code)
          dimension = REPORT_DIMENSIONS[capability_code]
          return true unless dimension

          category, period = dimension
          ReportGrant.where(
            permission_profile_revision_id: revision_id,
            report_category: [ category, "all" ],
            period_scope: period,
            branch_scope: %w[current_branch assigned_branches all_brand_branches]
          ).exists?
        end
      end
    end
  end
end
