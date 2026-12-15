require "rails_helper"
require "digest"

RSpec.describe "Permission Profile PostgreSQL runtime authority" do
  let(:organization) { create(:organization_record) }
  let(:brand) { organization.owning_brand }
  let(:branch) { create(:branch_record, organization:, brand:) }
  let(:owner) do
    Identity::Infrastructure::Persistence::OwnerIdentityRecord.create!(
      owner_code: "runtime-authority-owner",
      display_name: "Runtime Authority Owner",
      status: "active"
    )
  end
  let(:user) do
    create(
      :identity_user_record,
      organization_id: organization.id,
      brand_id: brand.id,
      classification: "staff"
    )
  end
  let(:profile) do
    AccessControl::Infrastructure::Persistence::PermissionProfileRecord.create!(
      brand_id: brand.id,
      name: "Runtime authority",
      description: "Explicit guarded-runtime grants",
      status: "active"
    )
  end
  let(:revision) do
    AccessControl::Infrastructure::Persistence::PermissionProfileRevisionRecord.create!(
      permission_profile: profile,
      brand_id: brand.id,
      version: 1,
      status: "published",
      created_by_owner_identity_id: owner.id,
      published_at: Time.current
    )
  end
  let(:membership) do
    AccessControl::Infrastructure::Persistence::WorkforceBranchMembershipRecord.create!(
      user:,
      brand_id: brand.id,
      branch_id: branch.id,
      permission_profile_revision: revision,
      status: "active",
      assigned_at: Time.current,
      assigned_by_owner_identity_id: owner.id
    )
  end
  let(:session_secret) { "permission-profile-runtime-secret" }
  let(:session) do
    Identity::Infrastructure::Persistence::AuthenticationSessionRecord.create!(
      user:,
      brand_id: brand.id,
      workforce_branch_membership_id: membership.id,
      security_version: user.security_version,
      secret_verifier_digest: Digest::SHA256.hexdigest(session_secret),
      csrf_verifier_digest: "b" * 64,
      authenticated_at: Time.current,
      last_seen_at: Time.current,
      idle_expires_at: 30.minutes.from_now,
      absolute_expires_at: 12.hours.from_now
    )
  end

  def grant(capability_code)
    AccessControl::Infrastructure::Persistence::PermissionGrantRecord.create!(
      permission_profile_revision: revision,
      capability_code:
    )
  end

  def authority?(capability, requested_branch: branch.id, authorized_at: Time.current)
    sql = ApplicationRecord.sanitize_sql_array([
      <<~SQL.squish,
        SELECT public.access_control_permission_profile_authority_is_current(
          ?::varchar, ?::uuid, ?::uuid, ?::uuid,
          ?::uuid, ?::varchar, ?::uuid, ?::timestamptz
        )
      SQL
      session_secret,
      user.id,
      organization.id,
      requested_branch,
      session.id,
      capability,
      membership.id,
      authorized_at
    ])
    ApplicationRecord.connection.select_value(sql)
  end

  it "allows only an exact active-session, Branch, membership, and capability intersection" do
    grant("pos.payments.refund.approve")

    expect(authority?("pos.payments.refund.approve")).to be(true)
    expect(authority?("pos.payments.refund.execute")).to be(false)
    expect(authority?("pos.payments.refund.approve", requested_branch: SecureRandom.uuid)).to be(false)
    expect(authority?("pos.payments.refund.approve", authorized_at: 6.minutes.ago)).to be(false)
    expect(authority?("pos.payments.refund.approve", authorized_at: 6.seconds.from_now)).to be(false)

    session.update!(revoked_at: Time.current)
    expect(authority?("pos.payments.refund.approve")).to be(false)
  end

  it "requires the explicit daily sales report grant in addition to the capability" do
    grant("pos.reporting.daily_close.read")

    expect(authority?("pos.reporting.daily_close.read")).to be(false)

    AccessControl::Infrastructure::Persistence::ReportPermissionGrantRecord.create!(
      permission_profile_revision: revision,
      report_category: "sales",
      period_scope: "daily",
      branch_scope: "current_branch"
    )

    expect(
      AccessControl::Infrastructure::Persistence::ReportPermissionGrantRecord.where(
        permission_profile_revision: revision,
        report_category: "sales",
        period_scope: "daily",
        branch_scope: "current_branch"
      )
    ).to exist
    grant("pos.payments.refund.approve")
    expect(authority?("pos.payments.refund.approve")).to be(true)

    expect(authority?("pos.reporting.daily_close.read")).to be(true)
  end
end
