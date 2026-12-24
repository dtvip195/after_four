require "rails_helper"

RSpec.describe "Owner Employee Directory", type: :request do
  let(:brand) { create(:brand_record, platform_status: "active") }
  let(:owner_password) { "owner employee directory password" }
  let(:owner) do
    Identity::Infrastructure::Persistence::OwnerIdentityRecord.create!(
      owner_code: "employee-directory-owner",
      display_name: "Employee Directory Owner",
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
  let!(:branch_one) { create(:branch_record, brand:, name: "Chi nhánh Một", platform_status: "active") }
  let!(:branch_two) { create(:branch_record, brand:, name: "Chi nhánh Hai", platform_status: "active") }

  before { sign_in_owner }

  def sign_in_owner
    post "/api/v1/owner/authentication/verification",
      params: { brand_id: brand.slug, owner_id: owner.owner_code, password: owner_password },
      headers: { "Origin" => "http://localhost:5173" }, as: :json
    expect(response).to have_http_status(:created), response.body
    @owner_csrf = response.parsed_body.dig("session", "csrf_token")
  end

  def owner_headers(version: nil)
    headers = { "Origin" => "http://localhost:5173", "X-Owner-CSRF-Token" => @owner_csrf }
    headers["If-Match"] = %Q("v#{version}") unless version.nil?
    headers
  end

  def published_revision(branch:)
    user = create(:identity_user_record, brand_id: branch.brand_id, username: "profile-helper-#{SecureRandom.hex(4)}")
    create_permission_profile_membership(user:, branch:).permission_profile_revision_id
  end

  def employee_params(code: "directory.employee", name: "Directory Employee", assignments: [])
    {
      employee_code: code,
      display_name: name,
      phone: "0901234567",
      national_id: "012345678901",
      date_of_birth: "1992-04-15",
      gender: "female",
      address: "12 Nguyễn Huệ",
      province_city: "Thành phố Hồ Chí Minh",
      district: "Quận 1",
      ward: "Phường Bến Nghé",
      note: "Ghi chú kiểm thử",
      employee_type: "manager",
      status: "active",
      password: "employee correct horse battery staple",
      password_confirmation: "employee correct horse battery staple",
      assignments:
    }
  end

  it "creates, lists, updates and reconciles an Owner-scoped employee with CAS and audit" do
    branch_one_revision = published_revision(branch: branch_one)
    branch_two_revision = published_revision(branch: branch_two)
    params = employee_params(assignments: [
      { branch_id: branch_one.id, permission_profile_revision_id: branch_one_revision },
      { branch_id: branch_two.id, permission_profile_revision_id: branch_two_revision }
    ])

    post "/api/v1/owner/brand/employees", params:, headers: owner_headers, as: :json

    expect(response).to have_http_status(:created), response.body
    employee_id = response.parsed_body.fetch("id")
    employee = Workforce::Infrastructure::Persistence::EmployeeRecord.find(employee_id)
    user = Identity::Infrastructure::Persistence::UserRecord.find_by!(username: "directory.employee")
    expect(employee).to have_attributes(
      brand_id: brand.id, employee_code: "directory.employee", display_name: "Directory Employee",
      employee_type: "manager", status: "active", phone: "0901234567", national_id: "012345678901"
    )
    expect(employee).to have_attributes(
      date_of_birth: Date.new(1992, 4, 15), gender: "female", address: "12 Nguyễn Huệ",
      province_city: "Thành phố Hồ Chí Minh", district: "Quận 1", ward: "Phường Bến Nghé"
    )
    expect(AccessControl::Infrastructure::Persistence::WorkforceBranchMembershipRecord.where(user_id: user.id, status: "active").count).to eq(2)
    orphan = Workforce::Infrastructure::Persistence::EmployeeRecord.create!(
      brand_id: brand.id, employee_code: "directory.orphan", display_name: "Hồ sơ chưa cấp tài khoản",
      employee_type: "staff", status: "active"
    )

    get "/api/v1/owner/brand/employees", headers: owner_headers, as: :json

    expect(response).to have_http_status(:ok), response.body
    listed = response.parsed_body.fetch("employees")
    expect(listed.map { |item| item.fetch("id") }).to include(employee.id)
    expect(listed.map { |item| item.fetch("id") }).to include(orphan.id)
    expect(listed.find { |item| item.fetch("id") == employee.id }).to include(
      "employee_code" => "directory.employee",
      "display_name" => "Directory Employee",
      "phone" => "0901234567",
      "national_id" => "012345678901",
      "date_of_birth" => "1992-04-15",
      "gender" => "female",
      "address" => "12 Nguyễn Huệ",
      "province_city" => "Thành phố Hồ Chí Minh",
      "district" => "Quận 1",
      "ward" => "Phường Bến Nghé",
      "employee_type" => "manager",
      "status" => "active"
    )

    patch "/api/v1/owner/brand/employees/#{employee.id}",
      params: params.merge(display_name: "Updated Employee", status: "suspended", assignments: [
        { branch_id: branch_two.id, permission_profile_revision_id: branch_two_revision }
      ]), headers: owner_headers(version: employee.lock_version), as: :json

    expect(response).to have_http_status(:ok), response.body
    expect(employee.reload).to have_attributes(display_name: "Updated Employee", status: "suspended")
    expect(user.reload.status).to eq("suspended")
    expect(AccessControl::Infrastructure::Persistence::WorkforceBranchMembershipRecord.where(user_id: user.id, status: "active").pluck(:branch_id)).to eq([ branch_two.id ])

    patch "/api/v1/owner/brand/employees/#{employee.id}",
      params: params.merge(display_name: "Stale Update"), headers: owner_headers(version: 0), as: :json

    expect(response).to have_http_status(:conflict), response.body
    expect(response.parsed_body.dig("error", "code")).to eq("employee_conflict")
    expect(employee.reload.display_name).to eq("Updated Employee")
    expect(Platform::Administration::Infrastructure::Persistence::EventRecord.where(action: "identity.workforce_employee.updated").exists?).to be(true)
  end

  it "rejects a future date of birth without creating an employee" do
    post "/api/v1/owner/brand/employees",
      params: employee_params.merge(date_of_birth: (Date.current + 1.day).iso8601),
      headers: owner_headers, as: :json

    expect(response).to have_http_status(:unprocessable_content), response.body
    expect(response.parsed_body.dig("error", "code")).to eq("employee_invalid_input")
    expect(Identity::Infrastructure::Persistence::UserRecord.find_by(username: "directory.employee")).to be_nil
  end

  it "keeps the directory Brand-scoped and rejects a cross-Brand assignment" do
    foreign_brand = create(:brand_record, platform_status: "active")
    foreign_branch = create(:branch_record, brand: foreign_brand, platform_status: "active")
    foreign_revision = published_revision(branch: foreign_branch)

    post "/api/v1/owner/brand/employees", params: employee_params(assignments: [
      { branch_id: foreign_branch.id, permission_profile_revision_id: foreign_revision }
    ]), headers: owner_headers, as: :json

    expect(response).to have_http_status(:forbidden), response.body
    expect(response.parsed_body.dig("error", "code")).to eq("employee_management_denied")
    expect(Identity::Infrastructure::Persistence::UserRecord.find_by(username: "directory.employee")).to be_nil

    own_employee = Workforce::Infrastructure::Persistence::EmployeeRecord.create!(
      brand_id: brand.id, employee_code: "own.employee", display_name: "Own Employee",
      employee_type: "staff", status: "active"
    )
    foreign_employee = Workforce::Infrastructure::Persistence::EmployeeRecord.create!(
      brand_id: foreign_brand.id, employee_code: "foreign.employee", display_name: "Foreign Employee",
      employee_type: "staff", status: "active"
    )
    expect(own_employee.brand_id).to eq(brand.id)

    patch "/api/v1/owner/brand/employees/#{foreign_employee.id}",
      params: employee_params(code: "foreign.employee", name: "Tamper"),
      headers: owner_headers(version: foreign_employee.lock_version), as: :json

    expect(response).to have_http_status(:forbidden), response.body
    expect(foreign_employee.reload.display_name).to eq("Foreign Employee")
  end

  it "denies Manager and Staff at the Owner employee API boundary" do
    manager_password = "manager employee directory password"
    manager = create(:identity_user_record, brand_id: brand.id, username: "directory-manager", classification: "manager", password: manager_password, password_confirmation: manager_password)
    staff_password = "staff employee directory password"
    staff = create(:identity_user_record, brand_id: brand.id, username: "directory-staff", classification: "staff", password: staff_password, password_confirmation: staff_password)

    [ [ manager, manager_password ], [ staff, staff_password ] ].each do |user, password|
      cookies.delete(Rails.configuration.x.identity.session_cookie_name)
      cookies.delete(Rails.configuration.x.identity.legacy_workforce_session_cookie_name)
      post "/api/v1/auth/session", params: { brand_id: brand.slug, username: user.username, password: }, headers: { "Origin" => "http://localhost:5173" }, as: :json
      expect(response).to have_http_status(:created), response.body

      post "/api/v1/owner/brand/employees", params: employee_params(code: "denied.#{user.username}"), headers: { "Origin" => "http://localhost:5173" }, as: :json

      expect(response).to have_http_status(:unauthorized), response.body
      expect(response.parsed_body.dig("error", "code")).to eq("authentication_required")
      expect(Identity::Infrastructure::Persistence::UserRecord.find_by(username: "denied.#{user.username}")).to be_nil
    end
  end
end
