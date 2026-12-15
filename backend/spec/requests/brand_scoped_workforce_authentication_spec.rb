require "rails_helper"

RSpec.describe "Brand-scoped workforce authentication", type: :request do
  let(:organization) { create(:organization_record) }
  let(:brand) { organization.owning_brand }
  let(:owner) do
    Identity::Infrastructure::Persistence::OwnerIdentityRecord.create!(
      email: "branch-owner@example.test",
      display_name: "Branch Owner",
      owner_code: "branch-owner",
      webauthn_user_handle: SecureRandom.urlsafe_base64(32),
      password: "owner password for test",
      password_confirmation: "owner password for test",
      status: "active",
      activated_at: Time.current
    )
  end
  let(:user) do
    create(
      :identity_user_record,
      organization_id: organization.id,
      brand_id: brand.id,
      username: "shift.manager",
      account_name: "Shift Manager",
      classification: "manager",
      password: "correct horse battery staple"
    )
  end
  let(:first_branch) { create(:branch_record, organization:, brand:, name: "Hội An") }
  let(:second_branch) { create(:branch_record, organization:, brand:, name: "Đà Nẵng") }
  let(:profile) do
    AccessControl::Infrastructure::Persistence::PermissionProfileRecord.create!(
      brand_id: brand.id,
      name: "POS operations",
      description: "Operate assigned POS Branches",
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
  let!(:first_membership) { create_membership(first_branch) }
  let!(:second_membership) { create_membership(second_branch) }

  def create_membership(branch)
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

  def sign_in(brand_id: brand.slug, username: user.username,
    password: "correct horse battery staple")
    post "/api/v1/auth/session",
      params: { brand_id:, username:, password: },
      headers: { "Origin" => "http://localhost:5173" },
      as: :json
  end

  def latest_session_for_user
    Identity::Infrastructure::Persistence::AuthenticationSessionRecord
      .where(user_id: user.id, brand_id: brand.id)
      .order(created_at: :desc)
      .first!
  end

  it "authenticates within the Brand namespace without MFA and starts without Branch access" do
    sign_in

    expect(response).to have_http_status(:created), response.body
    expect(response.parsed_body.fetch("session")).to include(
      "user_id" => user.id,
      "brand_id" => brand.id,
      "branch_id" => nil,
      "workforce_branch_membership_id" => nil
    )
    session = latest_session_for_user
    expect(session).to have_attributes(
      user_id: user.id,
      brand_id: brand.id,
      workforce_branch_membership_id: nil,
      security_version: user.security_version
    )
  end

  it "lists all active Branch memberships and establishes one server-validated context" do
    sign_in
    csrf = response.parsed_body.dig("session", "csrf_token")

    get "/api/v1/auth/session/branches", as: :json
    expect(response).to have_http_status(:ok), response.body
    expect(response.parsed_body.fetch("memberships").pluck("id"))
      .to contain_exactly(first_membership.id, second_membership.id)

    patch "/api/v1/auth/session/branch",
      params: { membership_id: second_membership.id },
      headers: {
        "Origin" => "http://localhost:5173",
        "X-CSRF-Token" => csrf
      },
      as: :json
    expect(response).to have_http_status(:no_content), response.body

    get "/api/v1/auth/session", as: :json
    expect(response).to have_http_status(:ok), response.body
    expect(response.parsed_body.fetch("session")).to include(
      "brand_id" => brand.id,
      "branch_id" => second_branch.id,
      "workforce_branch_membership_id" => second_membership.id
    )
  end

  it "denies incorrect Brand/account combinations" do
    other_organization = create(:organization_record)

    sign_in(brand_id: other_organization.owning_brand.slug)

    expect(response).to have_http_status(:unauthorized)
    expect(
      Identity::Infrastructure::Persistence::AuthenticationSessionRecord.where(user_id: user.id).count
    ).to eq(0)
  end

  it "allows password authentication but exposes no operational Branch for an unassigned account" do
    first_membership.destroy!
    second_membership.destroy!

    sign_in
    expect(response).to have_http_status(:created), response.body

    get "/api/v1/auth/session/branches", as: :json
    expect(response).to have_http_status(:ok), response.body
    expect(response.parsed_body.fetch("memberships")).to eq([])
  end

  it "rejects a Branch membership belonging to another account" do
    other_user = create(
      :identity_user_record,
      organization_id: organization.id,
      brand_id: brand.id,
      username: "other.staff",
      password: "other correct horse battery staple"
    )
    foreign_membership = AccessControl::Infrastructure::Persistence::WorkforceBranchMembershipRecord.create!(
      user: other_user,
      brand_id: brand.id,
      branch_id: first_branch.id,
      permission_profile_revision: revision,
      status: "active",
      assigned_at: Time.current,
      assigned_by_owner_identity_id: owner.id
    )
    sign_in
    csrf = response.parsed_body.dig("session", "csrf_token")

    patch "/api/v1/auth/session/branch",
      params: { membership_id: foreign_membership.id },
      headers: {
        "Origin" => "http://localhost:5173",
        "X-CSRF-Token" => csrf
      },
      as: :json

    expect(response).to have_http_status(:forbidden), response.body
    expect(latest_session_for_user)
      .to have_attributes(workforce_branch_membership_id: nil)
  end
end
