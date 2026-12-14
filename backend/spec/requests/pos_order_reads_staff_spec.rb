require "rails_helper"

RSpec.describe "POS Order reads for Branch Staff", type: :request do
  # The real Workforce lineage reader deliberately rejects any open Active Record
  # transaction so uncommitted assignment history can never become authorization
  # evidence. These request proofs therefore need committed fixtures and exact
  # cleanup instead of the suite's normal transactional wrapper.
  self.use_transactional_tests = false

  before do |example|
    @now = Time.now.utc.change(usec: 0)
    @organization = create(:organization_record)
    @organization_ids = [ @organization.id ]
    @brand = create(:brand_record, organization: @organization)
    @branch = create(:branch_record, brand: @brand)
    @approver = create(:identity_user_record, organization_id: @organization.id)
    @staff = create(
      :identity_user_record,
      organization_id: @organization.id,
      username: "pos-read-staff-#{SecureRandom.hex(4)}",
      password: password,
      password_confirmation: password
    )
    @employee = Workforce::Infrastructure::Persistence::EmployeeRecord.create!(
      organization_id: @organization.id
    )
    create_role_assignment unless example.metadata[:without_role]
    create_user_employee_link unless example.metadata[:without_link]
    create_employee_branch_assignment(
      effective_from: example.metadata[:expired_assignment] ? @now - 2.hours : @now - 1.hour,
      effective_until: example.metadata[:expired_assignment] ? @now - 1.hour : nil
    ) unless example.metadata[:without_assignment]
    @order = Orders::Infrastructure::Persistence::OrderRecord.create!(
      branch_id: @branch.id,
      created_by_actor_id: @staff.id,
      order_number: "AF-STAFF-READ",
      channel: "dine_in",
      status: "draft",
      total_amount: 45_000,
      currency_code: "VND",
        commercial_schema_version: 1,
      creation_idempotency_key: "pos-staff-read-#{SecureRandom.uuid}",
      creation_request_fingerprint: "b" * 64
    )
  end

  after do
    clean_nontransactional_identity_fixture
  end

  it "requires effective Role, User–Employee Link, and Employee Branch Assignment evidence" do
    cookie = sign_in_staff

    get "/api/v1/branches/#{@branch.id}/orders/#{@order.id}", headers: { "Cookie" => cookie }

    expect(response).to have_http_status(:ok)
    expect(response.parsed_body.dig("data", "id")).to eq(@order.id)
  end

  it "resolves only the Staff member's trusted POS Branch context" do
    other_branch = create(:branch_record, brand: @brand)
    cookie = sign_in_staff

    get "/api/v1/pos/catalog-contexts", headers: { "Cookie" => cookie }

    expect(response).to have_http_status(:ok)
    branches = response.parsed_body.dig("data", "attributes", "brands", 0, "branches")
    expect(branches.map { |branch| branch.fetch("id") }).to eq([ @branch.id ])
    expect(branches.first.fetch("capabilities")).to include(
      "pos.catalog.menu.read",
      "pos.orders.create",
      "pos.payments.cash.confirm"
    )
    expect(branches.first.fetch("capabilities")).not_to include(
      "pos.orders.cancel.approve",
      "pos.payments.refund.execute"
    )
    expect(response.body).not_to include(other_branch.id)

    get "/api/v1/branches/#{other_branch.id}/menu", headers: { "Cookie" => cookie }
    expect(response).to have_http_status(:not_found)
  end

  it "fails closed when no effective Employee Branch Assignment exists", :without_assignment do
    cookie = sign_in_staff

    get "/api/v1/pos/catalog-contexts", headers: { "Cookie" => cookie }

    expect(response).to have_http_status(:not_found)
    expect(response.parsed_body.dig("error", "code")).to eq("resource_not_found")
  end

  it "rejects subsequent POS context reads after Session revocation" do
    cookie = sign_in_staff
    session = Identity::Infrastructure::Persistence::AuthenticationSessionRecord.find_by!(user_id: @staff.id)
    session.update!(revoked_at: @now, revocation_reason: "request-test")

    get "/api/v1/pos/catalog-contexts", headers: { "Cookie" => cookie }

    expect(response).to have_http_status(:unauthorized)
    expect(response.parsed_body.dig("error", "code")).to eq("authentication_required")
  end

  it "conceals the resource when the Role Assignment is missing", :without_role do
    expect_forbidden_resource_to_be_concealed
  end

  it "does not let client claims elevate a Staff principal whose Role Assignment is missing", :without_role do
    expect_client_claims_cannot_elevate_denied_staff
  end

  it "conceals the resource when the User–Employee Link is missing", :without_link do
    expect_forbidden_resource_to_be_concealed
  end

  it "conceals the resource when the Employee Branch Assignment is missing", :without_assignment do
    expect_forbidden_resource_to_be_concealed
  end

  it "conceals the resource when the Employee Branch Assignment is expired", :expired_assignment do
    expect_forbidden_resource_to_be_concealed
  end

  it "does not disclose an Order from another Branch" do
    other_branch = create(:branch_record, brand: @brand)
    other_order = create_legacy_confirmed_order(
      branch: other_branch,
      order_number: "AF-OTHER-BRANCH",
      total_amount: 55_000,
      fingerprint: "c" * 64
    )
    cookie = sign_in_staff

    get "/api/v1/branches/#{other_branch.id}/orders/#{other_order.id}", headers: { "Cookie" => cookie }

    expect(response).to have_http_status(:not_found)
    expect(response.parsed_body.dig("error", "code")).to eq("resource_not_found")
  end

  it "does not disclose an Order from another Organization" do
    other_organization = create(:organization_record)
    @organization_ids << other_organization.id
    other_brand = create(:brand_record, organization: other_organization)
    other_branch = create(:branch_record, brand: other_brand)
    other_order = create_legacy_confirmed_order(
      branch: other_branch,
      order_number: "AF-OTHER-ORGANIZATION",
      total_amount: 65_000,
      fingerprint: "d" * 64
    )
    cookie = sign_in_staff

    get "/api/v1/branches/#{other_branch.id}/orders/#{other_order.id}", headers: { "Cookie" => cookie }

    expect(response).to have_http_status(:not_found)
    expect(response.parsed_body.dig("error", "code")).to eq("resource_not_found")
  end

  private

  def create_legacy_confirmed_order(branch:, order_number:, total_amount:, fingerprint:)
    order = nil
    Orders::Infrastructure::Persistence::OrderRecord.transaction do
      order = Orders::Infrastructure::Persistence::OrderRecord.create!(
        branch_id: branch.id,
        created_by_actor_id: @approver.id,
        order_number: order_number,
        channel: "takeaway",
        status: "confirmed",
        commercial_schema_version: 1,
        total_amount: total_amount,
        currency_code: "VND",
        creation_idempotency_key: "#{order_number}-#{SecureRandom.uuid}",
        creation_request_fingerprint: fingerprint
      )
      Payments::Infrastructure::Persistence::PaymentRecord.create!(
        order_id: order.id,
        target_amount: total_amount,
        currency_code: "VND"
      )
    end
    order
  end

  def password
    "correct horse battery staple"
  end

  def sign_in_staff
    post "/api/v1/auth/session",
      params: {
        organization_id: @organization.id,
        username: @staff.username,
        password: password
      },
      headers: { "Origin" => "http://localhost:5173" }
    expect(response).to have_http_status(:created)

    response.headers.fetch("Set-Cookie").split(";", 2).first
  end

  def create_role_assignment
    Identity::Infrastructure::Persistence::RoleAssignmentRecord.create!(
      user_id: @staff.id,
      organization_id: @organization.id,
      brand_id: @brand.id,
      branch_id: @branch.id,
      role_code: "staff",
      effective_from: @now - 1.hour,
      owner_approval_reference: SecureRandom.uuid,
      approved_by_user_id: @approver.id
    )
  end

  def create_user_employee_link
    Identity::Infrastructure::Persistence::UserEmployeeLinkRecord.create!(
      user_id: @staff.id,
      employee_id: @employee.id,
      organization_id: @organization.id,
      effective_from: @now - 1.hour,
      owner_approval_reference: SecureRandom.uuid,
      approved_by_user_id: @approver.id
    )
  end

  def create_employee_branch_assignment(effective_from:, effective_until:)
    Workforce::Infrastructure::Persistence::EmployeeBranchAssignmentRecord.create!(
      organization_id: @organization.id,
      brand_id: @brand.id,
      employee_id: @employee.id,
      branch_id: @branch.id,
      assignment_kind: "primary",
      effective_from: effective_from,
      effective_until: effective_until,
      reason: "POS read request test",
      owner_approval_reference: SecureRandom.uuid,
      approved_by_actor_reference: @approver.id
    )
  end

  def expect_forbidden_resource_to_be_concealed
    cookie = sign_in_staff

    get "/api/v1/branches/#{@branch.id}/orders/#{@order.id}", headers: { "Cookie" => cookie }

    expect(response).to have_http_status(:not_found)
    expect(response.parsed_body.dig("error", "code")).to eq("resource_not_found")
  end

  def expect_client_claims_cannot_elevate_denied_staff
    cookie = sign_in_staff
    expect(OrderingComposition).not_to receive(:order_read_query)

    get "/api/v1/branches/#{@branch.id}/orders/#{@order.id}",
      params: {
        actor_id: @approver.id,
        user_id: @approver.id,
        role: "owner",
        organization_id: @organization.id,
        branch_id: @branch.id,
        resource_branch_id: @branch.id,
        capability: "pos.orders.read"
      },
      headers: { "Cookie" => cookie }

    expect(response).to have_http_status(:not_found)
    expect(response.parsed_body.dig("error", "code")).to eq("resource_not_found")
    expect(response.parsed_body).not_to have_key("data")
    expect(response.body).not_to include(@order.id, @order.order_number)
    expect(controller.current_business_authorization).to be_nil
  end

  def clean_nontransactional_identity_fixture
    return unless @organization

    connection = ActiveRecord::Base.connection
    protected_triggers.each do |table, trigger|
      connection.execute("ALTER TABLE #{table} DISABLE TRIGGER #{trigger}")
    end

    user_ids = Identity::Infrastructure::Persistence::UserRecord
      .where(organization_id: @organization_ids).pluck(:id)
    branch_ids = Organization::Infrastructure::Persistence::BranchRecord
      .joins(:brand).where(brands: { organization_id: @organization_ids }).pluck(:id)
    Identity::Infrastructure::Persistence::SessionMfaAssuranceRecord
      .where(organization_id: @organization_ids).delete_all
    Identity::Infrastructure::Persistence::AuthenticationSessionRecord.where(user_id: user_ids).delete_all
    truncate_order_aggregates_as_database_owner
    Workforce::Infrastructure::Persistence::EmployeeBranchAssignmentRecord
      .where(organization_id: @organization_ids).delete_all
    Identity::Infrastructure::Persistence::UserEmployeeLinkRecord
      .where(organization_id: @organization_ids).delete_all
    Identity::Infrastructure::Persistence::RoleAssignmentRecord
      .where(organization_id: @organization_ids).delete_all
    Workforce::Infrastructure::Persistence::EmployeeRecord
      .where(organization_id: @organization_ids).delete_all
    Identity::Infrastructure::Persistence::UserRecord.where(id: user_ids).delete_all
    Organization::Infrastructure::Persistence::BranchRecord.where(id: branch_ids).delete_all
    ActiveRecord::Base.transaction do
      Organization::Infrastructure::Persistence::OrganizationRecord.where(id: @organization_ids).delete_all
      Organization::Infrastructure::Persistence::BrandRecord.where(organization_id: @organization_ids).delete_all
    end
  ensure
    protected_triggers.reverse_each do |table, trigger|
      connection&.execute("ALTER TABLE #{table} ENABLE TRIGGER #{trigger}")
    end
  end

  def protected_triggers
    [
      %w[session_mfa_assurances session_mfa_assurances_protect_history],
      %w[employee_branch_assignments employee_branch_assignments_protect_history],
      %w[user_employee_links user_employee_links_protect_history],
      %w[role_assignments role_assignments_protect_history],
      %w[organizations ALL]
    ]
  end
end
