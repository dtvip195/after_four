require "rails_helper"

RSpec.describe AccessControl::Application::UseCases::AuthorizeOwnerBranchOperation do
  let(:brand) { create(:brand_record) }
  let(:branch) { create(:branch_record, brand:) }
  let(:owner) do
    Identity::Infrastructure::Persistence::OwnerIdentityRecord.create!(
      owner_code: "owner-branch-authority",
      display_name: "Owner Branch Authority",
      status: "active",
      activated_at: Time.current
    )
  end
  let(:assignment) do
    Identity::Infrastructure::Persistence::OwnerBrandAssignmentRecord.create!(
      owner_identity: owner,
      brand_id: brand.id,
      status: "active",
      assigned_at: Time.current,
      assigned_by_type: "system_migration",
      assigned_by_id: SecureRandom.uuid
    )
  end
  let(:session) do
    Identity::Infrastructure::Persistence::OwnerAuthenticationSessionRecord.create!(
      owner_identity: owner,
      owner_brand_assignment: assignment,
      brand_id: brand.id,
      authentication_method: "password",
      secret_verifier_digest: "a" * 64,
      csrf_verifier_digest: "b" * 64,
      authenticated_at: Time.current,
      last_seen_at: Time.current,
      idle_expires_at: 30.minutes.from_now,
      absolute_expires_at: 8.hours.from_now,
      security_version: owner.security_version,
      selected_branch_id: branch.id
    )
  end
  let(:context) do
    Identity::Application::Contracts::TrustedOwnerContext.__send__(
      :issue,
      owner_identity_id: owner.id,
      session_id: session.id,
      security_version: owner.security_version,
      brand_id: brand.id,
      owner_brand_assignment_id: assignment.id,
      selected_branch_id: branch.id
    )
  end
  let(:use_case) do
    directory = AccessControlContextDirectoryAdapter.new
    described_class.new(
      authority: AccessControl::Infrastructure::Adapters::ActiveRecordOwnerBranchAuthority.new(
        identity_authority: directory,
        branch_directory: directory
      )
    )
  end

  def request_for(target_branch)
    Identity::Application::Contracts::OwnerBusinessAuthorizationRequest.new(
      context:,
      capability: Identity::Domain::ValueObjects::PosCapability::ORDERS_CREATE,
      branch_id: Identity::Application::Contracts::IdentityBranchReference.new(target_branch.id),
      resource_branch_id:
        Identity::Application::Contracts::IdentityBranchReference.new(target_branch.id),
      correlation_reference:
        Identity::Application::Contracts::SafeFailureReference.new(SecureRandom.uuid)
    )
  end

  it "derives every Brand capability from current ownership for a Branch in the Brand" do
    result = use_case.call(context:, request: request_for(branch))

    expect(result).to be_allowed
    expect(result.authorization).to have_attributes(
      actor_id: assignment.id,
      brand_id: brand.id,
      branch_id: branch.id,
      membership_id: assignment.id,
      authority_kind: :brand_ownership
    )
    expect(result.authorization.granted_capabilities)
      .to contain_exactly(*AccessControl::Domain::PermissionCatalogue.identifiers)
  end

  it "issues sealed ownership authority for a registered Brand capability" do
    capability = Identity::Domain::ValueObjects::BrandCapability::CATALOG_CATEGORY_MANAGE
    request = Identity::Application::Contracts::OwnerBusinessAuthorizationRequest.new(
      context:,
      capability:,
      branch_id: Identity::Application::Contracts::IdentityBranchReference.new(branch.id),
      resource_branch_id: Identity::Application::Contracts::IdentityBranchReference.new(branch.id),
      correlation_reference: Identity::Application::Contracts::SafeFailureReference.new(
        SecureRandom.uuid
      )
    )

    result = use_case.call(context:, request:)

    expect(result).to be_allowed
    expect(result.authorization).to have_attributes(
      capability:,
      authority_kind: :brand_ownership,
      branch_id: branch.id,
      user_id: assignment.id
    )
  end

  it "denies a Branch from another Brand" do
    foreign_branch = create(:branch_record, brand: create(:brand_record))

    expect(use_case.call(context:, request: request_for(foreign_branch))).to be_denied
  end

  it "denies a revoked Owner session immediately" do
    session.update!(revoked_at: Time.current, revocation_reason: "owner_access_revoked")

    expect(use_case.call(context:, request: request_for(branch))).to be_denied
  end
end
