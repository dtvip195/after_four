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
      brand: brand,
      status: "active",
      assigned_at: Time.current,
      assigned_by_type: "platform_root",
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
      headers: { "Origin" => "http://localhost:5173" },
      as: :json
    expect(response).to have_http_status(:created), response.body
    @csrf = response.parsed_body.dig("session", "csrf_token")
  end

  def owner_headers
    {
      "Origin" => "http://localhost:5173",
      "X-Owner-CSRF-Token" => @csrf
    }
  end

  it "creates Branches and Manager/Staff accounts independently, without Organization" do
    post "/api/v1/owner/brand/branches",
      params: { name: "Hội An", timezone_name: "Asia/Ho_Chi_Minh" },
      headers: owner_headers,
      as: :json
    expect(response).to have_http_status(:created), response.body
    branch = BrandManagement::Infrastructure::Persistence::BranchRecord.find(
      response.parsed_body.dig("branch", "id")
    )
    expect(branch).to have_attributes(brand_id: brand.id)
    expect(branch.organization_id).to be_present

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
    expect(accounts.pluck(:organization_id)).to all(eq(branch.organization_id))
    expect(AccessControl::Infrastructure::Persistence::WorkforceBranchMembershipRecord.count)
      .to eq(0)
  end

  it "publishes a named profile and assigns an existing account at Branch Detail" do
    post "/api/v1/owner/brand/branches",
      params: { name: "Đà Nẵng", timezone_name: "Asia/Ho_Chi_Minh" },
      headers: owner_headers,
      as: :json
    branch_id = response.parsed_body.dig("branch", "id")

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

    patch "/api/v1/auth/session/branch",
      params: { membership_id: },
      headers: {
        "Origin" => "http://localhost:5173",
        "X-CSRF-Token" => workforce_csrf
      },
      as: :json
    expect(response).to have_http_status(:no_content), response.body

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
end
