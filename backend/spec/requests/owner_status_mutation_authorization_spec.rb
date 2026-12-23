require "rails_helper"

RSpec.describe "Owner-only Branch and workforce status mutations", type: :request do
  let(:brand) { create(:brand_record, platform_status: "active") }
  let(:owner_password) { "owner status mutation password" }
  let(:owner) do
    Identity::Infrastructure::Persistence::OwnerIdentityRecord.create!(
      owner_code: "status-owner",
      display_name: "Status Owner",
      password: owner_password,
      password_confirmation: owner_password,
      password_changed_at: Time.current,
      status: "active",
      activated_at: Time.current
    )
  end
  let!(:owner_assignment) do
    Identity::Infrastructure::Persistence::OwnerBrandAssignmentRecord.create!(
      owner_identity: owner,
      brand_id: brand.id,
      status: "active",
      assigned_at: Time.current,
      assigned_by_type: "system_migration",
      assigned_by_id: SecureRandom.uuid
    )
  end
  let!(:branch) do
    create(:branch_record, brand:, name: "Status Branch", platform_status: "active")
  end
  let(:manager_password) { "manager status mutation password" }
  let!(:manager) do
    create(:identity_user_record,
      brand_id: brand.id, username: "status-manager", account_name: "Status Manager",
      classification: "manager", password: manager_password,
      password_confirmation: manager_password)
  end
  let(:staff_password) { "staff status mutation password" }
  let!(:staff) do
    create(:identity_user_record,
      brand_id: brand.id, username: "status-staff", account_name: "Status Staff",
      classification: "staff", password: staff_password,
      password_confirmation: staff_password)
  end
  let!(:manager_membership) { create_permission_profile_membership(user: manager, branch:) }
  let!(:staff_membership) { create_permission_profile_membership(user: staff, branch:) }

  before do
    sign_in_owner
  end

  def sign_in_owner
    post "/api/v1/owner/authentication/verification",
      params: { brand_id: brand.slug, owner_id: owner.owner_code, password: owner_password },
      headers: { "Origin" => "http://localhost:5173" }, as: :json
    expect(response).to have_http_status(:created), response.body
    @owner_csrf = response.parsed_body.dig("session", "csrf_token")
  end

  def owner_headers(version: nil)
    headers = {
      "Origin" => "http://localhost:5173",
      "X-Owner-CSRF-Token" => @owner_csrf
    }
    headers["If-Match"] = %Q("v#{version}") unless version.nil?
    headers
  end

  def sign_in_workforce(user, password)
    start_separate_brand_operational_browser
    post "/api/v1/auth/session",
      params: { brand_id: brand.slug, username: user.username, password: },
      headers: { "Origin" => "http://localhost:5173" }, as: :json
    expect(response).to have_http_status(:created), response.body
  end

  it "allows the Owner to mutate same-Brand Branch and account status with CAS" do
    patch "/api/v1/owner/brand/branches/#{branch.id}/status",
      params: { status: "suspended" },
      headers: owner_headers(version: branch.lock_version), as: :json

    expect(response).to have_http_status(:ok), response.body
    expect(response.parsed_body.fetch("branch")).to include(
      "id" => branch.id, "status" => "suspended", "version" => branch.lock_version + 1
    )

    patch "/api/v1/owner/brand/accounts/#{manager.id}/status",
      params: { status: "suspended" },
      headers: owner_headers(version: manager.lock_version), as: :json

    expect(response).to have_http_status(:ok), response.body
    expect(response.parsed_body.fetch("account")).to include(
      "id" => manager.id, "status" => "suspended", "version" => manager.lock_version + 1
    )
  end

  it "rejects missing and stale CAS versions without mutating the resource" do
    patch "/api/v1/owner/brand/branches/#{branch.id}/status",
      params: { status: "suspended" }, headers: owner_headers, as: :json

    expect(response).to have_http_status(:unprocessable_content), response.body
    expect(response.parsed_body.dig("error", "code")).to eq("invalid_input")
    expect(branch.reload.platform_status).to eq("active")

    patch "/api/v1/owner/brand/branches/#{branch.id}/status",
      params: { status: "suspended" },
      headers: owner_headers(version: branch.lock_version + 1), as: :json

    expect(response).to have_http_status(:conflict), response.body
    expect(response.parsed_body.dig("error", "code")).to eq("conflict")
    expect(branch.reload.platform_status).to eq("active")
  end

  it "rejects reopening a closed Branch" do
    patch "/api/v1/owner/brand/branches/#{branch.id}/status",
      params: { status: "closed" },
      headers: owner_headers(version: branch.lock_version), as: :json

    expect(response).to have_http_status(:ok), response.body
    expect(branch.reload.platform_status).to eq("closed")

    patch "/api/v1/owner/brand/branches/#{branch.id}/status",
      params: { status: "active" },
      headers: owner_headers(version: branch.lock_version), as: :json

    expect(response).to have_http_status(:unprocessable_content), response.body
    expect(response.parsed_body.dig("error", "code")).to eq("invalid_input")
    expect(branch.reload.platform_status).to eq("closed")
  end

  it "rejects a cross-Brand target without changing it" do
    foreign_brand = create(:brand_record, platform_status: "active")
    foreign_branch = create(:branch_record, brand: foreign_brand, platform_status: "active")
    foreign_account = create(:identity_user_record,
      brand_id: foreign_brand.id, username: "foreign-status-staff", account_name: "Foreign Status Staff",
      classification: "staff", password: "foreign status password",
      password_confirmation: "foreign status password")

    patch "/api/v1/owner/brand/branches/#{foreign_branch.id}/status",
      params: { status: "suspended" },
      headers: owner_headers(version: foreign_branch.lock_version), as: :json

    expect(response).to have_http_status(:forbidden), response.body
    expect(response.parsed_body.dig("error", "code")).to eq("brand_management_denied")
    expect(foreign_branch.reload.platform_status).to eq("active")

    patch "/api/v1/owner/brand/accounts/#{foreign_account.id}/status",
      params: { status: "suspended" },
      headers: owner_headers(version: foreign_account.lock_version), as: :json

    expect(response).to have_http_status(:forbidden), response.body
    expect(response.parsed_body.dig("error", "code")).to eq("workforce_management_denied")
    expect(foreign_account.reload.status).to eq("active")
  end

  it "rejects Manager status mutation at the Owner API boundary" do
    sign_in_workforce(manager, manager_password)

    patch "/api/v1/owner/brand/branches/#{branch.id}/status",
      params: { status: "suspended" }, headers: { "Origin" => "http://localhost:5173" }, as: :json

    expect(response).to have_http_status(:unauthorized), response.body
    expect(response.parsed_body.dig("error", "code")).to eq("authentication_required")
    expect(branch.reload.platform_status).to eq("active")

    post "/api/v1/owner/administration/branches/#{branch.id}/suspension",
      headers: { "Origin" => "http://localhost:5173" }, as: :json

    expect(response).to have_http_status(:unauthorized), response.body
    expect(response.parsed_body.dig("error", "code")).to eq("authentication_required")
    expect(branch.reload.platform_status).to eq("active")
  end

  it "rejects Staff status mutation at the Owner API boundary" do
    sign_in_workforce(staff, staff_password)

    patch "/api/v1/owner/brand/accounts/#{manager.id}/status",
      params: { status: "deactivated" },
      headers: { "Origin" => "http://localhost:5173" }, as: :json

    expect(response).to have_http_status(:unauthorized), response.body
    expect(response.parsed_body.dig("error", "code")).to eq("authentication_required")
    expect(manager.reload.status).to eq("active")

    post "/api/v1/owner/administration/workforce/#{manager.id}/status",
      params: { status: "deactivated", reason: "direct API denial check" },
      headers: { "Origin" => "http://localhost:5173" }, as: :json

    expect(response).to have_http_status(:unauthorized), response.body
    expect(response.parsed_body.dig("error", "code")).to eq("authentication_required")
    expect(manager.reload.status).to eq("active")
  end
end
