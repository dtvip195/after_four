require "rails_helper"

RSpec.describe "Brand Operational Session authorization" do
  let(:brand) { create(:brand_record) }
  let(:branch) { create(:branch_record, brand:) }
  let(:root) do
    Identity::Infrastructure::Persistence::PlatformRootIdentityRecord.create!(
      singleton_key: 1,
      email: "root-brand-session@example.test",
      display_name: "Root Brand session",
      webauthn_user_handle: SecureRandom.urlsafe_base64(32),
      status: "active",
      activated_at: Time.current
    )
  end
  let(:assignment_owner) do
    Identity::Infrastructure::Persistence::OwnerIdentityRecord.create!(
      owner_code: "owner-brand-session",
      display_name: "Owner Brand Session",
      status: "active"
    )
  end

  before do
    AccessControlComposition.default_role_provisioner.call(
      brand_id: brand.id,
      created_by_platform_root_identity_id: root.id
    )
  end

  def authorization_context_for(role_key)
    user = create(
      :identity_user_record,
      brand_id: brand.id,
      classification: role_key
    )
    profile = AccessControl::Infrastructure::Persistence::PermissionProfileRecord.find_by!(
      brand_id: brand.id,
      system_key: role_key
    )
    revision = profile.revisions.find_by!(version: 1)
    membership = AccessControl::Infrastructure::Persistence::WorkforceBranchMembershipRecord.create!(
      user_id: user.id,
      brand_id: brand.id,
      branch_id: branch.id,
      permission_profile_revision: revision,
      status: "active",
      assigned_at: Time.current,
      assigned_by_owner_identity_id: assignment_owner.id
    )
    session = Identity::Infrastructure::Persistence::AuthenticationSessionRecord.create!(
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
    actor = Identity::Application::Contracts::BrandAuthenticatedActor.new(
      user_id: user.id,
      brand_id: brand.id,
      branch_id: branch.id,
      workforce_branch_membership_id: membership.id,
      session_id: session.id,
      security_version: user.security_version
    )
    [
      Identity::Application::Contracts::TrustedAuthorizationContext.__send__(
        :issue_from_verified_actor,
        actor
      ),
      session
    ]
  end

  def correlation_reference
    Identity::Application::Contracts::SafeFailureReference.new(SecureRandom.uuid)
  end

  it "authorizes Manager POS and catalogue operations through the same session" do
    context, session = authorization_context_for("manager")
    pos_request = Identity::Application::Contracts::BusinessAuthorizationRequest.new(
      context:,
      capability: Identity::Domain::ValueObjects::PosCapability::ORDERS_CREATE,
      branch_id: Identity::Application::Contracts::IdentityBranchReference.new(branch.id),
      resource_branch_id: Identity::Application::Contracts::IdentityBranchReference.new(branch.id),
      correlation_reference: correlation_reference
    )
    catalogue_request = Identity::Application::Contracts::BrandAuthorizationRequest.new(
      context:,
      capability: Identity::Domain::ValueObjects::BrandCapability::CATALOG_PRODUCT_MANAGE,
      correlation_reference: correlation_reference
    )

    pos = AccessControlComposition.business_authorization.call(context:, request: pos_request)
    catalogue = IdentityComposition.brand_authorization_use_case.call(
      context:,
      request: catalogue_request
    )

    expect(pos).to be_allowed
    expect(catalogue).to be_allowed
    expect(pos.authorization.session_id).to eq(session.id)
    expect(catalogue.authorization.session_id).to eq(session.id)
  end

  it "denies Staff catalogue administration while preserving POS sales access" do
    context, = authorization_context_for("staff")
    pos_request = Identity::Application::Contracts::BusinessAuthorizationRequest.new(
      context:,
      capability: Identity::Domain::ValueObjects::PosCapability::ORDERS_CREATE,
      branch_id: Identity::Application::Contracts::IdentityBranchReference.new(branch.id),
      resource_branch_id: Identity::Application::Contracts::IdentityBranchReference.new(branch.id),
      correlation_reference: correlation_reference
    )
    catalogue_request = Identity::Application::Contracts::BrandAuthorizationRequest.new(
      context:,
      capability: Identity::Domain::ValueObjects::BrandCapability::CATALOG_PRODUCT_MANAGE,
      correlation_reference: correlation_reference
    )

    expect(AccessControlComposition.business_authorization.call(
      context:,
      request: pos_request
    )).to be_allowed
    expect(IdentityComposition.brand_authorization_use_case.call(
      context:,
      request: catalogue_request
    )).to be_denied
  end

  it "observes role replacement on the next decision without trusting stale session claims" do
    context, = authorization_context_for("manager")
    catalogue_request = Identity::Application::Contracts::BrandAuthorizationRequest.new(
      context:,
      capability: Identity::Domain::ValueObjects::BrandCapability::CATALOG_PRODUCT_MANAGE,
      correlation_reference: correlation_reference
    )
    expect(IdentityComposition.brand_authorization_use_case.call(
      context:,
      request: catalogue_request
    )).to be_allowed

    staff_revision = AccessControl::Infrastructure::Persistence::PermissionProfileRecord.find_by!(
      brand_id: brand.id,
      system_key: "staff"
    ).revisions.find_by!(version: 1)
    AccessControl::Infrastructure::Persistence::WorkforceBranchMembershipRecord.find(
      context.workforce_branch_membership_id
    ).update!(permission_profile_revision: staff_revision)

    expect(IdentityComposition.brand_authorization_use_case.call(
      context:,
      request: catalogue_request
    )).to be_denied
  end

  it "denies a suspended membership through the existing session" do
    context, = authorization_context_for("staff")
    request = Identity::Application::Contracts::BusinessAuthorizationRequest.new(
      context:,
      capability: Identity::Domain::ValueObjects::PosCapability::ORDERS_CREATE,
      branch_id: Identity::Application::Contracts::IdentityBranchReference.new(branch.id),
      resource_branch_id: Identity::Application::Contracts::IdentityBranchReference.new(branch.id),
      correlation_reference: correlation_reference
    )
    membership = AccessControl::Infrastructure::Persistence::WorkforceBranchMembershipRecord.find(
      context.workforce_branch_membership_id
    )
    membership.update!(status: "suspended")

    expect(AccessControlComposition.business_authorization.call(
      context:,
      request:
    )).to be_denied
  end
end
