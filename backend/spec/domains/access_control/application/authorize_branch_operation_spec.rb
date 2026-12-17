require "rails_helper"

RSpec.describe AccessControl::Application::UseCases::AuthorizeBranchOperation do
  let(:brand) { create(:brand_record) }
  let(:branch) { create(:branch_record, brand:) }
  let(:owner) do
    Identity::Infrastructure::Persistence::OwnerIdentityRecord.create!(
      owner_code: "permission-owner",
      display_name: "Permission Owner",
      status: "active"
    )
  end
  let(:user) do
    create(
      :identity_user_record,
      brand_id: brand.id,
      classification: "manager"
    )
  end
  let(:profile) do
    AccessControl::Infrastructure::Persistence::PermissionProfileRecord.create!(
      brand_id: brand.id,
      name: "Explicit grants",
      description: "Only the capabilities selected by the Owner",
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
      user_id: user.id,
      brand_id: brand.id,
      branch_id: branch.id,
      permission_profile_revision: revision,
      status: "active",
      assigned_at: Time.current,
      assigned_by_owner_identity_id: owner.id
    )
  end
  let(:session) do
    Identity::Infrastructure::Persistence::AuthenticationSessionRecord.create!(
      user:,
      brand_id: brand.id,
      workforce_branch_membership_id: membership.id,
      security_version: user.security_version,
      secret_verifier_digest: "a" * 64,
      csrf_verifier_digest: "b" * 64,
      authenticated_at: Time.current,
      last_seen_at: Time.current,
      idle_expires_at: 30.minutes.from_now,
      absolute_expires_at: 12.hours.from_now
    )
  end
  let(:context) do
    actor = Identity::Application::Contracts::BrandAuthenticatedActor.new(
      user_id: user.id,
      brand_id: brand.id,
      branch_id: branch.id,
      workforce_branch_membership_id: membership.id,
      session_id: session.id,
      security_version: user.security_version
    )
    Identity::Application::Contracts::TrustedAuthorizationContext.__send__(
      :issue_from_verified_actor,
      actor
    )
  end
  let(:authority) do
    directory = AccessControlContextDirectoryAdapter.new
    AccessControl::Infrastructure::Adapters::ActiveRecordBranchPermissionAuthority.new(
      identity_authority: directory,
      branch_directory: directory
    )
  end
  let(:use_case) { described_class.new(authority:) }

  def request_for(capability, requested_branch: branch.id)
    Identity::Application::Contracts::BusinessAuthorizationRequest.new(
      context:,
      capability:,
      branch_id: Identity::Application::Contracts::IdentityBranchReference.new(requested_branch),
      resource_branch_id: Identity::Application::Contracts::IdentityBranchReference.new(requested_branch),
      correlation_reference:
        Identity::Application::Contracts::SafeFailureReference.new(SecureRandom.uuid)
    )
  end

  def grant(capability_code)
    AccessControl::Infrastructure::Persistence::PermissionGrantRecord.create!(
      permission_profile_revision: revision,
      capability_code:
    )
  end

  it "does not grant anything from the Manager classification" do
    result = use_case.call(
      context:,
      request: request_for(Identity::Domain::ValueObjects::PosCapability::ORDERS_READ)
    )

    expect(result).to be_denied
  end

  it "allows a Staff or Manager only through the pinned revision grant" do
    grant("pos.orders.read")
    grant("pos.payments.refund.approve")

    result = use_case.call(
      context:,
      request: request_for(Identity::Domain::ValueObjects::PosCapability::ORDERS_READ)
    )

    expect(result).to be_allowed
    expect(result.authorization).to have_attributes(
      membership_id: membership.id,
      branch_id: branch.id,
      role_key: nil,
      granted_capabilities: [ "pos.orders.read", "pos.payments.refund.approve" ]
    )
  end

  it "resolves capabilities through the pinned role-revision parent" do
    staff_profile = AccessControl::Infrastructure::Persistence::PermissionProfileRecord.create!(
      brand_id: brand.id,
      name: "Nhân viên kế thừa",
      description: "Quyền Nhân viên được ghim theo phiên bản",
      status: "active"
    )
    staff_revision = AccessControl::Infrastructure::Persistence::PermissionProfileRevisionRecord.create!(
      permission_profile: staff_profile,
      brand_id: brand.id,
      version: 1,
      status: "published",
      created_by_owner_identity_id: owner.id,
      published_at: Time.current
    )
    AccessControl::Infrastructure::Persistence::PermissionGrantRecord.create!(
      permission_profile_revision: staff_revision,
      capability_code: "pos.orders.create"
    )
    revision.update!(parent_permission_profile_revision: staff_revision)
    grant("pos.orders.cancel.approve")

    result = use_case.call(
      context:,
      request: request_for(Identity::Domain::ValueObjects::PosCapability::ORDERS_CREATE)
    )

    expect(result).to be_allowed
    expect(result.authorization.granted_capabilities)
      .to contain_exactly("pos.orders.create", "pos.orders.cancel.approve")
  end

  it "derives retained semantic authority from the explicit grant, not classification" do
    user.update!(classification: "staff")
    grant("pos.cash.sessions.close")

    result = use_case.call(
      context:,
      request: request_for(Identity::Domain::ValueObjects::PosCapability::CASH_SESSIONS_CLOSE)
    )

    expect(result).to be_allowed
    expect(result.authorization.authority_kind).to eq(:permission_profile)
  end

  it "retains elevated read semantics only when the read capability is explicitly granted" do
    user.update!(classification: "staff")
    grant("pos.payments.review.read")

    result = use_case.call(
      context:,
      request: request_for(Identity::Domain::ValueObjects::PosCapability::PAYMENTS_REVIEW_READ)
    )

    expect(result).to be_allowed
    expect(result.authorization.authority_kind).to eq(:permission_profile)
  end

  it "intersects report action, category, period, and Branch scope" do
    grant("pos.inventory.cost.read")
    AccessControl::Infrastructure::Persistence::ReportPermissionGrantRecord.create!(
      permission_profile_revision: revision,
      report_category: "all",
      period_scope: "daily",
      branch_scope: "current_branch"
    )

    daily_only = use_case.call(
      context:,
      request: request_for(Identity::Domain::ValueObjects::PosCapability::INVENTORY_COST_READ)
    )
    expect(daily_only).to be_denied

    AccessControl::Infrastructure::Persistence::ReportPermissionGrantRecord.create!(
      permission_profile_revision: revision,
      report_category: "all",
      period_scope: "custom",
      branch_scope: "current_branch"
    )
    allowed = use_case.call(
      context:,
      request: request_for(Identity::Domain::ValueObjects::PosCapability::INVENTORY_COST_READ)
    )
    expect(allowed).to be_allowed
  end

  it "rejects a forged Branch even when the profile grants the action" do
    grant("pos.orders.read")

    result = use_case.call(
      context:,
      request: request_for(
        Identity::Domain::ValueObjects::PosCapability::ORDERS_READ,
        requested_branch: SecureRandom.uuid
      )
    )
    expect(result).to be_denied
  end
end
