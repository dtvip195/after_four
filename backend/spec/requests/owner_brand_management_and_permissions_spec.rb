require "rails_helper"

RSpec.describe "Owner Brand management and Permission Settings", type: :request do
  let(:brand) do
    BrandManagement::Infrastructure::Persistence::BrandRecord.create!(
      name: "Independent Brand",
      slug: "independent-brand",
      platform_status: "active"
    )
  end
  let(:owner) do
    Identity::Infrastructure::Persistence::OwnerIdentityRecord.create!(
      owner_code: "owner.independent",
      display_name: "Independent Owner",
      password: "owner correct horse battery staple",
      password_confirmation: "owner correct horse battery staple",
      password_changed_at: Time.current,
      status: "active",
      activated_at: Time.current
    )
  end
  let!(:assignment) do
    Identity::Infrastructure::Persistence::OwnerBrandAssignmentRecord.create!(
      owner_identity: owner,
      brand_id: brand.id,
      status: "active",
      assigned_at: Time.current,
      assigned_by_type: "system_migration",
      assigned_by_id: SecureRandom.uuid
    )
  end

  before do
    post "/api/v1/owner/authentication/verification",
      params: {
        brand_id: brand.slug,
        owner_id: owner.owner_code,
        password: "owner correct horse battery staple"
      },
      headers: {
        "Origin" => "http://localhost:5173",
        "REMOTE_ADDR" => "198.51.100.#{rand(1..254)}"
      },
      as: :json
    expect(response).to have_http_status(:created), response.body
    expect(response.headers["Set-Cookie"]).to include("after_four_brand_operational=")
    @csrf = response.parsed_body.dig("session", "csrf_token")
  end

  def owner_headers
    {
      "Origin" => "http://localhost:5173",
      "X-Owner-CSRF-Token" => @csrf
    }
  end

  it "lists and selects only active Branches in the authenticated Owner's Brand" do
    active_branch = BrandManagement::Infrastructure::Persistence::BranchRecord.create!(
      brand:,
      name: "Hà Nội",
      timezone_name: "Asia/Ho_Chi_Minh",
      platform_status: "active"
    )
    BrandManagement::Infrastructure::Persistence::BranchRecord.create!(
      brand:,
      name: "Tạm dừng",
      timezone_name: "Asia/Ho_Chi_Minh",
      platform_status: "suspended"
    )
    foreign_brand = create(:brand_record)
    foreign_branch = create(:branch_record, brand: foreign_brand, platform_status: "active")

    get "/api/v1/owner/session/branches", as: :json

    expect(response).to have_http_status(:ok), response.body
    attributes = response.parsed_body.dig("data", "attributes")
    expect(attributes.fetch("selected_branch_id")).to be_nil
    expect(attributes.fetch("branches")).to eq([
      {
        "id" => active_branch.id,
        "name" => "Hà Nội",
        "timezone_name" => "Asia/Ho_Chi_Minh"
      }
    ])
    version = attributes.fetch("version")

    patch "/api/v1/owner/session/branch",
      params: { branch_id: active_branch.id },
      headers: owner_headers.merge("If-Match" => %Q("v#{version}")),
      as: :json

    expect(response).to have_http_status(:ok), response.body
    expect(response.parsed_body.dig("data", "attributes", "selected_branch_id"))
      .to eq(active_branch.id)
    expect(Identity::Infrastructure::Persistence::OwnerAuthenticationSessionRecord.last)
      .to have_attributes(selected_branch_id: active_branch.id)

    patch "/api/v1/owner/session/branch",
      params: { branch_id: foreign_branch.id },
      headers: owner_headers,
      as: :json

    expect(response).to have_http_status(:not_found)
    expect(Identity::Infrastructure::Persistence::OwnerAuthenticationSessionRecord.last)
      .to have_attributes(selected_branch_id: active_branch.id)
  end

  it "creates Branches and Manager/Staff accounts directly under the Brand" do
    post "/api/v1/owner/brand/branches",
      params: { name: "Hội An", timezone_name: "Asia/Ho_Chi_Minh" },
      headers: owner_headers,
      as: :json
    expect(response).to have_http_status(:created), response.body
    branch = BrandManagement::Infrastructure::Persistence::BranchRecord.find(
      response.parsed_body.dig("branch", "id")
    )
    expect(branch).to have_attributes(brand_id: brand.id, platform_status: "suspended")
    expect(BrandManagement::Infrastructure::Persistence::BranchOperationalProfileRecord.find_by(
      branch_id: branch.id,
      brand_id: brand.id
    )).to have_attributes(onboarding_status: "configuring")

    %w[manager staff].each do |classification|
      post "/api/v1/owner/brand/accounts",
        params: {
          account_id: "#{classification}.one",
          account_name: "#{classification.capitalize} One",
          classification:,
          password: "#{classification} correct horse battery staple",
          password_confirmation: "#{classification} correct horse battery staple"
        },
        headers: owner_headers,
        as: :json
      expect(response).to have_http_status(:created), response.body
    end

    accounts = Identity::Infrastructure::Persistence::UserRecord.where(brand_id: brand.id)
    expect(accounts.pluck(:classification)).to contain_exactly("manager", "staff")
    expect(accounts.pluck(:brand_id)).to all(eq(brand.id))
    expect(AccessControl::Infrastructure::Persistence::WorkforceBranchMembershipRecord.count)
      .to eq(0)
  end

  it "publishes a named profile and assigns an existing account at Branch Detail" do
    post "/api/v1/owner/brand/branches",
      params: { name: "Đà Nẵng", timezone_name: "Asia/Ho_Chi_Minh" },
      headers: owner_headers,
      as: :json
    branch_id = response.parsed_body.dig("branch", "id")
    BrandManagement::Infrastructure::Persistence::BranchRecord
      .where(id: branch_id).update_all(platform_status: "active")

    post "/api/v1/owner/brand/accounts",
      params: {
        account_id: "operations.one",
        account_name: "Operations One",
        classification: "staff",
        password: "operations correct horse battery staple",
        password_confirmation: "operations correct horse battery staple"
      },
      headers: owner_headers,
      as: :json
    user_id = response.parsed_body.dig("account", "id")

    post "/api/v1/owner/settings/permissions/profiles",
      params: {
        name: "Daily POS",
        description: "Sell and read daily sales only",
        capability_codes: [ "pos.orders.read", "pos.reporting.daily_close.read" ],
        report_grants: [
          {
            report_category: "sales",
            period_scope: "daily",
            branch_scope: "current_branch"
          }
        ]
      },
      headers: owner_headers,
      as: :json
    expect(response).to have_http_status(:created), response.body
    profile = response.parsed_body.fetch("profile")
    profile_id = profile.fetch("id")
    revision_id = profile.fetch("revisions").first.fetch("id")

    post "/api/v1/owner/settings/permissions/profiles/#{profile_id}/revisions/#{revision_id}/publication",
      headers: owner_headers,
      as: :json
    expect(response).to have_http_status(:ok), response.body

    post "/api/v1/owner/settings/permissions/assignments",
      params: {
        user_id:,
        branch_id:,
        permission_profile_revision_id: revision_id
      },
      headers: owner_headers,
      as: :json
    expect(response).to have_http_status(:created), response.body
    expect(response.parsed_body.fetch("assignment")).to include(
      "user_id" => user_id,
      "branch_id" => branch_id,
      "permission_profile_name" => "Daily POS"
    )

    post "/api/v1/auth/session",
      params: {
        brand_id: brand.slug,
        username: "operations.one",
        password: "operations correct horse battery staple"
      },
      headers: { "Origin" => "http://localhost:5173" },
      as: :json
    expect(response).to have_http_status(:created), response.body
    workforce_csrf = response.parsed_body.dig("session", "csrf_token")
    membership_id = AccessControl::Infrastructure::Persistence::WorkforceBranchMembershipRecord
      .find_by!(user_id:, branch_id:).id
    get "/api/v1/auth/session/branches", as: :json
    branch_context_version = response.parsed_body.fetch("version")

    patch "/api/v1/auth/session/branch",
      params: { membership_id: },
      headers: {
        "Origin" => "http://localhost:5173",
        "X-CSRF-Token" => workforce_csrf,
        "If-Match" => %Q("v#{branch_context_version}")
      },
      as: :json
    expect(response).to have_http_status(:ok), response.body

    get "/api/v1/branches/#{branch_id}/orders", as: :json
    expect(response).to have_http_status(:ok), response.body
  end

  it "does not accept a client-supplied Brand scope" do
    other_brand = BrandManagement::Infrastructure::Persistence::BrandRecord.create!(
      name: "Other Brand",
      slug: "other-independent-brand",
      platform_status: "active"
    )

    post "/api/v1/owner/brand/branches",
      params: {
        brand_id: other_brand.id,
        name: "Injected Branch",
        timezone_name: "UTC"
      },
      headers: owner_headers,
      as: :json

    expect(response).to have_http_status(:created), response.body
    branch_id = response.parsed_body.dig("branch", "id")
    expect(BrandManagement::Infrastructure::Persistence::BranchRecord.find(branch_id).brand_id)
      .to eq(brand.id)
  end

  it "returns one Brand-scoped Owner dashboard summary from the authenticated assignment" do
    post "/api/v1/owner/brand/branches",
      params: { name: "Hội An", timezone_name: "Asia/Ho_Chi_Minh" },
      headers: owner_headers,
      as: :json
    expect(response).to have_http_status(:created), response.body

    post "/api/v1/owner/brand/accounts",
      params: {
        account_id: "manager.dashboard",
        account_name: "Dashboard Manager",
        classification: "manager",
        password: "manager correct horse battery staple",
        password_confirmation: "manager correct horse battery staple"
      },
      headers: owner_headers,
      as: :json
    expect(response).to have_http_status(:created), response.body

    get "/api/v1/owner/dashboard", as: :json

    expect(request.path_parameters).to include(
      controller: "api/v1/owner_dashboard",
      action: "show"
    )
    expect(response).to have_http_status(:ok), response.body
    expect(response.parsed_body.dig("brand", "id")).to eq(brand.id)
    expect(response.parsed_body.fetch("branches")).to include(
      "total" => 1,
      "active" => 0,
      "suspended" => 1
    )
    expect(response.parsed_body.fetch("workforce")).to include(
      "managers" => 1,
      "staff" => 0,
      "total" => 1
    )
  end

  it "uses the same authenticated Brand context for Growth without accepting a Brand parameter" do
    other_brand = BrandManagement::Infrastructure::Persistence::BrandRecord.create!(
      name: "Other Growth Brand",
      slug: "other-growth-brand",
      platform_status: "active"
    )

    get "/api/v1/owner/administration/growth-overview", as: :json

    expect(request.path_parameters).to include(
      controller: "api/v1/owner_administration",
      action: "growth_overview"
    )
    expect(response).to have_http_status(:ok), response.body
    branch_ids = response.parsed_body.dig("data", "branches").map do |row|
      row.dig("branch", "brand_id")
    end
    expect(branch_ids).not_to include(other_brand.id)
  end

  it "revokes dashboard and Growth access when the authenticated Owner assignment is no longer active" do
    reserve_owner = Identity::Infrastructure::Persistence::OwnerIdentityRecord.create!(
      owner_code: "reserve.owner",
      display_name: "Reserve Owner",
      status: "active",
      activated_at: Time.current
    )
    Identity::Infrastructure::Persistence::OwnerBrandAssignmentRecord.create!(
      owner_identity: reserve_owner,
      brand_id: brand.id,
      status: "active",
      assigned_at: Time.current,
      assigned_by_type: "system_migration",
      assigned_by_id: SecureRandom.uuid
    )
    policy = Identity::Infrastructure::Persistence::OwnerGovernancePolicyRecord
      .find_by!(version: "qualified-majority-v2")
    proposal = Identity::Infrastructure::Persistence::OwnerAssignmentProposalRecord.create!(
      brand_id: brand.id,
      target_owner_identity_id: owner.id,
      target_assignment_id: assignment.id,
      action: "emergency_suspend",
      status: "under_review",
      governance_policy: policy,
      eligible_assignment_ids: [],
      proposed_by_type: "platform_root",
      proposed_by_id: SecureRandom.uuid,
      reason: "Request authorization regression containment",
      root_countersign_required: false,
      expires_at: 72.hours.from_now,
      review_expires_at: 72.hours.from_now,
      policy_version: policy.version,
      approval_threshold: 0,
      decision_rule: "root_emergency_containment",
      correlation_id: SecureRandom.uuid
    )
    assignment.update!(
      status: "suspended",
      suspended_at: Time.current,
      suspension_proposal_id: proposal.id
    )

    get "/api/v1/owner/dashboard", as: :json
    expect(response).to have_http_status(:unauthorized)
    expect(response.parsed_body.dig("error", "code")).to eq("authentication_required")

    get "/api/v1/owner/administration/growth-overview", as: :json
    expect(response).to have_http_status(:unauthorized)
    expect(response.parsed_body.dig("error", "code")).to eq("authentication_required")
  end

  it "allows a Manager profile assignment to satisfy suspended Branch onboarding" do
    post "/api/v1/owner/brand/branches",
      params: { name: "Onboarding Branch", timezone_name: "Asia/Ho_Chi_Minh" },
      headers: owner_headers,
      as: :json
    branch_id = response.parsed_body.dig("branch", "id")

    post "/api/v1/owner/brand/accounts",
      params: {
        account_id: "onboarding.manager",
        account_name: "Onboarding Manager",
        classification: "manager",
        password: "manager correct horse battery staple",
        password_confirmation: "manager correct horse battery staple"
      },
      headers: owner_headers,
      as: :json
    user_id = response.parsed_body.dig("account", "id")

    post "/api/v1/owner/settings/permissions/profiles",
      params: {
        name: "Onboarding Manager",
        description: "Manager assignment used by the real onboarding prerequisite.",
        capability_codes: [ "pos.orders.read" ],
        report_grants: []
      },
      headers: owner_headers,
      as: :json
    profile = response.parsed_body.fetch("profile")
    revision_id = profile.fetch("revisions").first.fetch("id")
    post "/api/v1/owner/settings/permissions/profiles/#{profile.fetch('id')}/revisions/#{revision_id}/publication",
      headers: owner_headers,
      as: :json

    post "/api/v1/owner/settings/permissions/assignments",
      params: {
        user_id:,
        branch_id:,
        permission_profile_revision_id: revision_id
      },
      headers: owner_headers,
      as: :json
    expect(response).to have_http_status(:created), response.body

    get "/api/v1/owner/administration/branch-onboarding", as: :json
    expect(response).to have_http_status(:ok), response.body
    onboarding = response.parsed_body.dig("data", "onboarding").find do |row|
      row.fetch("branch_id") == branch_id
    end
    expect(onboarding.dig("prerequisites", "manager_assigned")).to be(true)
  end
end
