module AccessControl
  module Infrastructure
    module Persistence
      class ActiveRecordPermissionSettingsRepository
        include Application::Ports::PermissionSettingsRepository

        Profile = PermissionProfileRecord
        Revision = PermissionProfileRevisionRecord
        Grant = PermissionGrantRecord
        ReportGrant = ReportPermissionGrantRecord
        Membership = WorkforceBranchMembershipRecord
        OwnerAssignment = Identity::Infrastructure::Persistence::OwnerBrandAssignmentRecord
        User = Identity::Infrastructure::Persistence::UserRecord
        Branch = BrandManagement::Infrastructure::Persistence::BranchRecord

        def initialize(audit_log:, branch_onboarding:, clock: -> { Time.current })
          @audit_log = audit_log
          @branch_onboarding = branch_onboarding
          @clock = clock
        end

        def active_brand_for(owner_identity_id:)
          assignment = OwnerAssignment.find_by(owner_identity_id:, status: "active")
          assignment && { brand_id: assignment.brand_id, assignment_id: assignment.id }
        end

        def call(operation:, owner_identity_id:, brand_id:, input:)
          public_send(operation, owner_identity_id:, brand_id:, **input)
        rescue ActiveRecord::ActiveRecordError => error
          raise Application::Errors::RepositoryFailure, error.message
        end

        def list_profiles(owner_identity_id:, brand_id:)
          profiles = Profile.where(brand_id:).includes(
            revisions: [ :permission_grants, :report_permission_grants ]
          ).order(:name)
          { profiles: profiles.map { |profile| profile_snapshot(profile) } }
        end

        def list_assignments(owner_identity_id:, brand_id:)
          memberships = Membership.where(brand_id:).includes(
            :user, :branch, permission_profile_revision: :permission_profile
          ).order(:created_at)
          { assignments: memberships.map { |membership| membership_snapshot(membership) } }
        end

        def directory(owner_identity_id:, brand_id:)
          {
            accounts: User.where(brand_id:).order(:account_name).map { |user| user_snapshot(user) },
            branches: Branch.where(brand_id:).order(:name).map { |branch| branch_snapshot(branch) },
            published_revisions: Revision.joins(:permission_profile).where(
              brand_id:,
              status: "published",
              permission_profiles: { brand_id:, status: "active" }
            )
              .includes(:permission_profile).order(:created_at).map { |revision| revision_snapshot(revision) }
          }
        end

        def dashboard_summary(owner_identity_id:, brand_id:)
          profile_scope = Profile.where(brand_id:)
          membership_scope = Membership.where(brand_id:)
          {
            permissions: {
              profiles: profile_scope.count,
              published_profiles: profile_scope.where(status: "published").count,
              assigned_memberships: membership_scope.where(status: "active").count,
              unassigned_accounts: User.where(brand_id:).where.not(
                id: membership_scope.where(status: "active").select(:user_id)
              ).count
            }
          }
        end

        def create_profile(owner_identity_id:, brand_id:, name:, description:, capability_codes:,
          report_grants:)
          profile = Profile.transaction do
            created = Profile.create!(brand_id:, name:, description:, status: "draft")
            revision = create_revision_record!(
              profile: created,
              owner_identity_id:,
              capability_codes:,
              report_grants:
            )
            append_event!(
              owner_identity_id:,
              action: "access_control.permission_profile.created",
              target_type: "permission_profile",
              target_id: created.id,
              metadata: { brand_id:, revision_id: revision.id }
            )
            created
          end
          { profile: profile_snapshot(profile.reload) }
        end

        def create_revision(owner_identity_id:, brand_id:, profile_id:, name:, description:,
          capability_codes:, report_grants:)
          revision = Profile.transaction do
            profile = Profile.lock.find_by(id: profile_id, brand_id:)
            break nil unless profile && profile.status != "archived"
            break nil if profile.revisions.where(status: "draft").exists?

            profile.update!(name:, description:)
            created = create_revision_record!(
              profile:,
              owner_identity_id:,
              capability_codes:,
              report_grants:
            )
            append_event!(
              owner_identity_id:,
              action: "access_control.permission_profile.revision_created",
              target_type: "permission_profile_revision",
              target_id: created.id,
              metadata: { brand_id:, profile_id: profile.id, version: created.version }
            )
            created
          end
          revision && { revision: revision_snapshot(revision) }
        end

        def publish_revision(owner_identity_id:, brand_id:, profile_id:, revision_id:)
          revision = Revision.transaction do
            profile = Profile.lock.find_by(id: profile_id, brand_id:)
            break nil unless profile && profile.status != "archived"
            candidate = profile.revisions.lock.find_by(id: revision_id, brand_id:, status: "draft")
            break nil unless candidate
            break nil if candidate.permission_grants.empty? && candidate.report_permission_grants.empty?

            profile.revisions.where(status: "published").update_all(
              status: "superseded", superseded_at: now, updated_at: now
            )
            candidate.update!(status: "published", published_at: now)
            profile.update!(status: "active")
            append_event!(
              owner_identity_id:,
              action: "access_control.permission_profile.published",
              target_type: "permission_profile_revision",
              target_id: candidate.id,
              metadata: { brand_id:, profile_id: profile.id, version: candidate.version }
            )
            candidate
          end
          revision && { revision: revision_snapshot(revision) }
        end

        def archive_profile(owner_identity_id:, brand_id:, profile_id:)
          archived = Profile.transaction do
            profile = Profile.lock.find_by(id: profile_id, brand_id:)
            break false unless profile && profile.status != "archived"
            revision_ids = profile.revisions.select(:id)
            break false if Membership.where(
              brand_id:,
              permission_profile_revision_id: revision_ids,
              status: %w[active suspended]
            ).exists?

            profile.update!(status: "archived")
            append_event!(
              owner_identity_id:,
              action: "access_control.permission_profile.archived",
              target_type: "permission_profile",
              target_id: profile.id,
              metadata: { brand_id: }
            )
            true
          end
          archived && { archived: true, profile_id: }
        end

        def assign_account(owner_identity_id:, brand_id:, user_id:, branch_id:,
          permission_profile_revision_id:)
          membership = Membership.transaction do
            user = User.find_by(id: user_id, brand_id:, status: "active")
            branch = Branch.find_by(id: branch_id, brand_id:)
            revision = Revision.find_by(
              id: permission_profile_revision_id,
              brand_id:,
              status: "published"
            )
            break nil unless user && branch && revision &&
              assignment_branch_eligible?(user:, branch:)
            break nil unless user.brand_id == branch.brand_id
            break nil unless revision.permission_profile.status == "active"

            current = Membership.lock.find_by(
              user_id:,
              branch_id:,
              status: %w[active suspended]
            )
            assigned = if current
              current.update!(
                permission_profile_revision_id: revision.id,
                status: "active",
                assigned_at: now,
                assigned_by_owner_identity_id: owner_identity_id
              )
              current
            else
              Membership.create!(
                user_id:,
                brand_id:,
                branch_id:,
                permission_profile_revision_id: revision.id,
                status: "active",
                assigned_at: now,
                assigned_by_owner_identity_id: owner_identity_id
              )
            end
            append_event!(
              owner_identity_id:,
              action: "access_control.workforce_branch_membership.assigned",
              target_type: "workforce_branch_membership",
              target_id: assigned.id,
              metadata: {
                brand_id:,
                branch_id:,
                user_id:,
                permission_profile_revision_id:
              }
            )
            assigned
          end
          return unless membership

          { assignment: membership_snapshot(membership) }
        end

        def end_assignment(owner_identity_id:, brand_id:, membership_id:, reason:)
          membership = Membership.transaction do
            current = Membership.lock.find_by(
              id: membership_id,
              brand_id:,
              status: %w[active suspended]
            )
            break nil unless current

            current.update!(status: "ended", ended_at: now, end_reason: reason)
            append_event!(
              owner_identity_id:,
              action: "access_control.workforce_branch_membership.ended",
              target_type: "workforce_branch_membership",
              target_id: current.id,
              metadata: { brand_id:, branch_id: current.branch_id, user_id: current.user_id }
            )
            current
          end
          membership && { assignment: membership_snapshot(membership) }
        end

        private

        attr_reader :audit_log, :branch_onboarding, :clock

        def assignment_branch_eligible?(user:, branch:)
          return true if branch.platform_status == "active"
          return false unless branch.platform_status == "suspended" &&
            user.classification == "manager"

          branch_onboarding.manager_assignment_allowed?(
            branch_id: branch.id,
            brand_id: branch.brand_id
          )
        end

        def now
          clock.call.utc
        end

        def create_revision_record!(profile:, owner_identity_id:, capability_codes:, report_grants:)
          revision = Revision.create!(
            permission_profile_id: profile.id,
            brand_id: profile.brand_id,
            version: profile.revisions.maximum(:version).to_i + 1,
            status: "draft",
            created_by_owner_identity_id: owner_identity_id
          )
          capability_codes.each do |capability_code|
            Grant.create!(permission_profile_revision_id: revision.id, capability_code:)
          end
          report_grants.each do |grant|
            ReportGrant.create!(permission_profile_revision_id: revision.id, **grant)
          end
          revision
        end

        def profile_snapshot(profile)
          {
            id: profile.id,
            brand_id: profile.brand_id,
            name: profile.name,
            description: profile.description,
            status: profile.status,
            revisions: profile.revisions.order(:version).map { |revision| revision_snapshot(revision) }
          }
        end

        def revision_snapshot(revision)
          {
            id: revision.id,
            permission_profile_id: revision.permission_profile_id,
            brand_id: revision.brand_id,
            profile_name: revision.permission_profile.name,
            version: revision.version,
            status: revision.status,
            capability_codes: revision.permission_grants.order(:capability_code).pluck(:capability_code),
            report_grants: revision.report_permission_grants.order(
              :report_category, :period_scope, :branch_scope
            ).map do |grant|
              {
                report_category: grant.report_category,
                period_scope: grant.period_scope,
                branch_scope: grant.branch_scope
              }
            end,
            published_at: revision.published_at,
            superseded_at: revision.superseded_at
          }
        end

        def membership_snapshot(membership)
          {
            id: membership.id,
            user_id: membership.user_id,
            account_name: membership.user.account_name,
            classification: membership.user.classification,
            brand_id: membership.brand_id,
            branch_id: membership.branch_id,
            branch_name: membership.branch.name,
            permission_profile_revision_id: membership.permission_profile_revision_id,
            permission_profile_name: membership.permission_profile_revision.permission_profile.name,
            permission_profile_version: membership.permission_profile_revision.version,
            status: membership.status,
            assigned_at: membership.assigned_at,
            ended_at: membership.ended_at
          }
        end

        def user_snapshot(user)
          {
            id: user.id,
            account_identifier: user.username,
            account_name: user.account_name,
            classification: user.classification,
            status: user.status
          }
        end

        def branch_snapshot(branch)
          { id: branch.id, brand_id: branch.brand_id, name: branch.name, status: branch.platform_status }
        end

        def append_event!(owner_identity_id:, action:, target_type:, target_id:, metadata:)
          audit_log.append!(
            actor_type: "brand_owner",
            actor_id: owner_identity_id,
            action:,
            target_type:,
            target_id:,
            outcome: "succeeded",
            correlation_id: SecureRandom.uuid,
            policy_version: "permission-profiles-v1",
            metadata:,
            occurred_at: now,
            recorded_at: now
          )
        end
      end
    end
  end
end
