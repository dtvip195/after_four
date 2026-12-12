require "rails_helper"

RSpec.describe "Cash Session API", type: :request do
  self.use_transactional_tests = false

  let(:organization) { create(:organization_record) }
  let(:brand) { create(:brand_record, organization: organization) }
  let(:branch) { create(:branch_record, brand: brand, timezone_name: "Asia/Ho_Chi_Minh") }
  let(:approver) { create(:identity_user_record, organization_id: organization.id) }
  let(:password) { "correct horse battery staple" }
  let(:owner) do
    create(
      :identity_user_record,
      organization_id: organization.id,
      username: "cash-session-owner",
      password: password,
      password_confirmation: password
    )
  end
  let(:now) { Time.now.utc.change(usec: 0) }
  let!(:role_assignment) do
    Identity::Infrastructure::Persistence::RoleAssignmentRecord.create!(
      user_id: owner.id,
      organization_id: organization.id,
      role_code: "owner",
      effective_from: now - 1.hour,
      owner_approval_reference: SecureRandom.uuid,
      approved_by_user_id: approver.id
    )
  end

  after do
    connection = ActiveRecord::Base.connection
    truncate_guards.each { |table, trigger| connection.execute("ALTER TABLE public.#{table} DISABLE TRIGGER #{trigger}") }
    connection.execute("TRUNCATE TABLE public.audit_events, public.organizations CASCADE")
  ensure
    truncate_guards.reverse_each do |table, trigger|
      connection&.execute("ALTER TABLE public.#{table} ENABLE TRIGGER #{trigger}")
    end
  end

  it "opens, counts, retains a variance, requires Owner disposition, and closes" do
    cookie, csrf = sign_in_owner
    grant_owner_mfa("pos.cash.sessions.open")

    post sessions_path,
      params: { data: { opening_amount: "2000000" } },
      headers: mutation_headers(cookie, csrf).merge("Idempotency-Key" => "cash-open-request-0001"),
      as: :json

    expect(response).to have_http_status(:created), response.body
    session_id = response.parsed_body.dig("data", "id")
    expect(response.parsed_body.dig("data", "attributes")).to include(
      "status" => "open",
      "opening_expected" => { "amount" => "2000000", "currency" => "VND" },
      "opening_counted" => { "amount" => "2000000", "currency" => "VND" },
      "expected_cash" => { "amount" => "2000000", "currency" => "VND" },
      "movement_count" => 0
    )

    grant_owner_mfa("pos.cash.sessions.count")
    post "#{session_path}/counts",
      params: { data: { actual_amount: 1_999_000, reason: "Thiếu 1.000 VND khi kiểm đếm" } },
      headers: mutation_headers(cookie, csrf).merge("Idempotency-Key" => "cash-count-request-0001"),
      as: :json

    expect(response).to have_http_status(:created), response.body
    expect(response.parsed_body.dig("data", "attributes")).to include(
      "status" => "discrepancy_review",
      "variance" => { "amount" => "-1000", "currency" => "VND" },
      "discrepancy_disposition" => nil
    )

    grant_owner_mfa("pos.cash.sessions.close")
    post "#{session_path}/closes", params: {},
      headers: mutation_headers(cookie, csrf).merge("Idempotency-Key" => "cash-close-blocked-0001"),
      as: :json
    expect(response).to have_http_status(:conflict)
    expect(response.parsed_body.dig("error", "code")).to eq("cash_disposition_required")

    grant_owner_mfa("pos.cash.discrepancies.dispose")
    post "#{session_path}/discrepancy-dispositions",
      params: {
        data: {
          classification: "custody_exception",
          reason: "Owner reviewed and retained the discrepancy"
        }
      },
      headers: mutation_headers(cookie, csrf).merge("Idempotency-Key" => "cash-disposition-request-0001"),
      as: :json
    expect(response).to have_http_status(:created), response.body
    expect(response.parsed_body.dig("data", "attributes", "discrepancy_disposition"))
      .to eq("custody_exception")

    post "#{session_path}/closes", params: {},
      headers: mutation_headers(cookie, csrf).merge("Idempotency-Key" => "cash-close-request-0001"),
      as: :json
    expect(response).to have_http_status(:created), response.body
    expect(response.parsed_body.dig("data", "attributes")).to include(
      "status" => "closed",
      "variance" => { "amount" => "-1000", "currency" => "VND" },
      "discrepancy_disposition" => "custody_exception"
    )

    expect(CashManagement::Infrastructure::Persistence::CashMovementRecord.where(cash_session_id: session_id)).to be_empty
    expect(CashManagement::Infrastructure::Persistence::CashCountRecord.where(cash_session_id: session_id).count).to eq(2)
    expect(CashManagement::Infrastructure::Persistence::CashDiscrepancyRecord.find_by!(cash_session_id: session_id))
      .to have_attributes(status: "disposed", variance_amount: -1_000)
    expect(AuditEvent.where(subject_type: "CashSession", subject_id: session_id).count).to eq(4)
  end

  it "prevents a second active Session and conceals another Branch" do
    cookie, csrf = sign_in_owner
    grant_owner_mfa("pos.cash.sessions.open")
    headers = mutation_headers(cookie, csrf)

    post sessions_path,
      params: { data: { opening_amount: 2_000_000 } },
      headers: headers.merge("Idempotency-Key" => "cash-first-open-request"),
      as: :json
    expect(response).to have_http_status(:created), response.body

    post sessions_path,
      params: { data: { opening_amount: 2_000_000 } },
      headers: headers.merge("Idempotency-Key" => "cash-second-open-request"),
      as: :json
    expect(response).to have_http_status(:conflict)
    expect(response.parsed_body.dig("error", "code")).to eq("cash_session_already_active")

    other_organization = create(:organization_record)
    other_brand = create(:brand_record, organization: other_organization)
    other_branch = create(:branch_record, brand: other_brand)
    get "/api/v1/branches/#{other_branch.id}/cash-session", headers: { "Cookie" => cookie }
    expect(response).to have_http_status(:not_found)
  end

  it "preserves a canonical decimal-string amount beyond JavaScript's safe integer range" do
    cookie, csrf = sign_in_owner
    grant_owner_mfa("pos.cash.sessions.open")

    post sessions_path,
      params: {
        data: {
          opening_amount: "9007199254740993",
          reason: "Exact large-value transport contract acceptance"
        }
      },
      headers: mutation_headers(cookie, csrf).merge(
        "Idempotency-Key" => "cash-exact-decimal-string-open"
      ),
      as: :json

    expect(response).to have_http_status(:created), response.body
    expect(response.parsed_body.dig("data", "attributes", "opening_counted"))
      .to eq("amount" => "9007199254740993", "currency" => "VND")
  end

  it "replays exact lifecycle commands after terminal transitions and rejects changed input" do
    cookie, csrf = sign_in_owner
    headers = mutation_headers(cookie, csrf)
    grant_owner_mfa("pos.cash.sessions.open")
    open_key = "cash-terminal-replay-open-0001"

    2.times do
      post sessions_path,
        params: { data: { opening_amount: "2000000" } },
        headers: headers.merge("Idempotency-Key" => open_key),
        as: :json
      expect(response).to have_http_status(:created), response.body
    end
    expect(CashManagement::Infrastructure::Persistence::CashSessionRecord.count).to eq(1)

    post sessions_path,
      params: { data: { opening_amount: "2000001", reason: "Changed replay input" } },
      headers: headers.merge("Idempotency-Key" => open_key),
      as: :json
    expect(response).to have_http_status(:conflict)
    expect(response.parsed_body.dig("error", "code")).to eq("idempotency_conflict")

    grant_owner_mfa("pos.cash.sessions.count")
    count_key = "cash-terminal-replay-count-0001"
    post "#{session_path}/counts",
      params: { data: { actual_amount: "2000000" } },
      headers: headers.merge("Idempotency-Key" => count_key),
      as: :json
    expect(response).to have_http_status(:created), response.body

    grant_owner_mfa("pos.cash.sessions.close")
    close_key = "cash-terminal-replay-close-0001"
    2.times do
      post "#{session_path}/closes", params: {},
        headers: headers.merge("Idempotency-Key" => close_key),
        as: :json
      expect(response).to have_http_status(:created), response.body
      expect(response.parsed_body.dig("data", "attributes", "status")).to eq("closed")
    end

    post "#{session_path}/counts",
      params: { data: { actual_amount: "2000000" } },
      headers: headers.merge("Idempotency-Key" => count_key),
      as: :json
    expect(response).to have_http_status(:created), response.body
    expect(response.parsed_body.dig("data", "attributes", "status")).to eq("closed")

    post "#{session_path}/counts",
      params: { data: { actual_amount: "1999999", reason: "Changed replay input" } },
      headers: headers.merge("Idempotency-Key" => count_key),
      as: :json
    expect(response).to have_http_status(:conflict)
    expect(response.parsed_body.dig("error", "code")).to eq("idempotency_conflict")
    expect(CashManagement::Infrastructure::Persistence::CashCountRecord.where(count_type: "closing").count)
      .to eq(1)
  end

  it "replays a source movement only when every authoritative input matches" do
    cookie, csrf = sign_in_owner
    grant_owner_mfa("pos.cash.sessions.open")
    post sessions_path,
      params: { data: { opening_amount: "2000000" } },
      headers: mutation_headers(cookie, csrf).merge(
        "Idempotency-Key" => "cash-source-replay-open-0001"
      ),
      as: :json
    expect(response).to have_http_status(:created), response.body

    source_id = SecureRandom.uuid
    inputs = {
      organization_id: organization.id,
      branch_id: branch.id,
      actor_id: owner.id,
      movement_type: "customer_receipt",
      amount: 50_000,
      source_type: "payment_attempt",
      source_id: source_id,
      evidence_digest: nil,
      occurred_at: now,
      authority_kind: :owner
    }
    repository = CashManagementComposition.repository
    expect(repository.append_source_movement(**inputs).id).to eq(
      repository.append_source_movement(**inputs).id
    )
    expect do
      repository.append_source_movement(**inputs.merge(amount: 50_001))
    end.to raise_error(CashManagement::Domain::Errors::RuleViolation) { |error|
      expect(error.code).to eq("idempotency_conflict")
    }
    expect(
      CashManagement::Infrastructure::Persistence::CashMovementRecord.where(
        source_type: "payment_attempt", source_id: source_id
      ).count
    ).to eq(1)
  end

  it "hands custody to another Staff actor and executes one Owner-authorized top-up" do
    staff = create_branch_staff
    owner_cookie, owner_csrf = sign_in_owner
    grant_owner_mfa("pos.cash.sessions.open")
    post sessions_path,
      params: { data: { opening_amount: 2_000_000 } },
      headers: mutation_headers(owner_cookie, owner_csrf).merge(
        "Idempotency-Key" => "cash-handover-open-request"
      ),
      as: :json
    expect(response).to have_http_status(:created), response.body

    grant_owner_mfa("pos.cash.sessions.handover")
    post "#{session_path}/handovers",
      params: { data: { incoming_actor_id: staff.id, actual_amount: 2_000_000 } },
      headers: mutation_headers(owner_cookie, owner_csrf).merge(
        "Idempotency-Key" => "cash-handover-request-0001"
      ),
      as: :json
    expect(response).to have_http_status(:created), response.body
    handover_id = response.parsed_body.dig("data", "attributes", "pending_handover", "id")

    staff_cookie, staff_csrf = sign_in(staff)
    post "/api/v1/branches/#{branch.id}/cash-handovers/#{handover_id}/acceptances",
      params: {},
      headers: mutation_headers(staff_cookie, staff_csrf).merge(
        "Idempotency-Key" => "cash-handover-accept-0001"
      ),
      as: :json
    expect(response).to have_http_status(:created), response.body
    expect(response.parsed_body.dig("data", "attributes", "custodian_actor_id")).to eq(staff.id)

    grant_owner_mfa("pos.cash.movements.authorize")
    digest = Digest::SHA256.hexdigest("Owner top-up approval evidence")
    movement_data = {
      movement_type: "top_up",
      direction: 1,
      amount: 100_000,
      source_classification: "approved_float_increase",
      reason: "Owner approved additional operating float",
      evidence_digest: digest
    }
    movement_headers = mutation_headers(owner_cookie, owner_csrf).merge(
      "Idempotency-Key" => "cash-top-up-approval-0001"
    )
    post "#{session_path}/movement-authorizations",
      params: { data: movement_data }, headers: movement_headers, as: :json
    expect(response).to have_http_status(:created), response.body
    authorization_id = response.parsed_body.dig("data", "id")

    post "#{session_path}/movement-authorizations",
      params: { data: movement_data }, headers: movement_headers, as: :json
    expect(response).to have_http_status(:created), response.body
    expect(response.parsed_body.dig("data", "id")).to eq(authorization_id)

    post "#{session_path}/movement-authorizations",
      params: { data: movement_data.merge(amount: 100_001) },
      headers: movement_headers,
      as: :json
    expect(response).to have_http_status(:conflict), response.body
    expect(response.parsed_body.dig("error", "code")).to eq("idempotency_conflict")

    execution_digest = Digest::SHA256.hexdigest("Staff physical top-up evidence")
    post "/api/v1/branches/#{branch.id}/cash-movement-authorizations/#{authorization_id}/executions",
      params: { data: { evidence_digest: execution_digest } },
      headers: mutation_headers(staff_cookie, staff_csrf).merge(
        "Idempotency-Key" => "cash-top-up-execution-0001"
      ),
      as: :json
    expect(response).to have_http_status(:created), response.body
    expect(response.parsed_body.dig("data", "attributes")).to include(
      "status" => "executed",
      "executed_by_actor_id" => staff.id
    )

    get session_path, headers: { "Cookie" => staff_cookie }
    expect(response).to have_http_status(:ok), response.body
    expect(response.parsed_body.dig("data", "attributes")).to include(
      "expected_cash" => { "amount" => "2100000", "currency" => "VND" },
      "movement_count" => 1
    )
    expect(
      CashManagement::Infrastructure::Persistence::CashMovementRecord.where(
        source_type: "cash_movement_authorization",
        source_id: authorization_id
      ).count
    ).to eq(1)
  end

  it "force-closes with immutable variance evidence and permits later Owner disposition" do
    cookie, csrf = sign_in_owner
    grant_owner_mfa("pos.cash.sessions.open")
    post sessions_path,
      params: { data: { opening_amount: 2_000_000 } },
      headers: mutation_headers(cookie, csrf).merge("Idempotency-Key" => "force-close-open-0001"),
      as: :json
    session_id = response.parsed_body.dig("data", "id")

    grant_owner_mfa("pos.cash.sessions.force_close")
    post "#{session_path}/forced-closes",
      params: { data: { actual_amount: 1_990_000, reason: "Custodian unavailable during recovery" } },
      headers: mutation_headers(cookie, csrf).merge("Idempotency-Key" => "force-close-request-0001"),
      as: :json
    expect(response).to have_http_status(:created), response.body
    expect(response.parsed_body.dig("data", "attributes")).to include(
      "status" => "closed",
      "forced_close" => true,
      "variance" => { "amount" => "-10000", "currency" => "VND" }
    )

    grant_owner_mfa("pos.cash.discrepancies.dispose")
    post "#{session_path}/discrepancy-dispositions",
      params: { data: { classification: "custody_exception", reason: "Owner reviewed recovery count" } },
      headers: mutation_headers(cookie, csrf).merge("Idempotency-Key" => "force-close-disposition-0001"),
      as: :json
    expect(response).to have_http_status(:created), response.body
    expect(CashManagement::Infrastructure::Persistence::CashSessionRecord.find(session_id))
      .to have_attributes(status: "closed", discrepancy_disposition: "custody_exception")
  end

  private

  def sign_in_owner
    post "/api/v1/auth/session",
      params: { organization_id: organization.id, username: owner.username, password: password },
      headers: { "Origin" => "http://localhost:5173" }
    expect(response).to have_http_status(:created)
    [
      response.headers.fetch("Set-Cookie").split(";", 2).first,
      response.parsed_body.dig("session", "csrf_token")
    ]
  end

  def sign_in(user)
    post "/api/v1/auth/session",
      params: { organization_id: organization.id, username: user.username, password: password },
      headers: { "Origin" => "http://localhost:5173" }
    expect(response).to have_http_status(:created), response.body
    [
      response.headers.fetch("Set-Cookie").split(";", 2).first,
      response.parsed_body.dig("session", "csrf_token")
    ]
  end

  def create_branch_staff
    staff = create(
      :identity_user_record,
      organization_id: organization.id,
      username: "cash-session-staff",
      password: password,
      password_confirmation: password
    )
    employee = Workforce::Infrastructure::Persistence::EmployeeRecord.create!(
      organization_id: organization.id
    )
    Identity::Infrastructure::Persistence::RoleAssignmentRecord.create!(
      user_id: staff.id,
      organization_id: organization.id,
      brand_id: brand.id,
      branch_id: branch.id,
      role_code: "staff",
      effective_from: now - 1.hour,
      owner_approval_reference: SecureRandom.uuid,
      approved_by_user_id: owner.id
    )
    Identity::Infrastructure::Persistence::UserEmployeeLinkRecord.create!(
      user_id: staff.id,
      employee_id: employee.id,
      organization_id: organization.id,
      effective_from: now - 1.hour,
      owner_approval_reference: SecureRandom.uuid,
      approved_by_user_id: owner.id
    )
    Workforce::Infrastructure::Persistence::EmployeeBranchAssignmentRecord.create!(
      organization_id: organization.id,
      brand_id: brand.id,
      employee_id: employee.id,
      branch_id: branch.id,
      assignment_kind: "primary",
      effective_from: now - 1.hour,
      reason: "Cash custody request test",
      owner_approval_reference: SecureRandom.uuid,
      approved_by_actor_reference: owner.id
    )
    staff
  end

  def grant_owner_mfa(action_code)
    session = Identity::Infrastructure::Persistence::AuthenticationSessionRecord.find_by!(user_id: owner.id)
    Identity::Infrastructure::Persistence::SessionMfaAssuranceRecord.create!(
      session_id: session.id,
      user_id: owner.id,
      organization_id: organization.id,
      branch_id: nil,
      action_code: action_code,
      factor_class: "test",
      verified_at: now - 1.minute,
      expires_at: now + 5.minutes
    )
  end

  def mutation_headers(cookie, csrf)
    {
      "Cookie" => cookie,
      "Origin" => "http://localhost:5173",
      "X-CSRF-Token" => csrf
    }
  end

  def sessions_path
    "/api/v1/branches/#{branch.id}/cash-sessions"
  end

  def session_path
    "/api/v1/branches/#{branch.id}/cash-session"
  end

  def truncate_guards
    [
      %w[audit_events audit_events_reject_truncate],
      %w[brand_owner_memberships brand_owner_memberships_reject_truncate],
      %w[employee_branch_assignments employee_branch_assignments_reject_truncate],
      %w[employees employees_reject_truncate],
      %w[owner_membership_decisions owner_membership_decisions_reject_truncate],
      %w[owner_membership_proposals owner_membership_proposals_reject_truncate],
      %w[organization_audit_events organization_audit_events_reject_truncate],
      %w[platform_administration_events platform_administration_events_reject_truncate],
      %w[role_assignments role_assignments_reject_truncate],
      %w[session_mfa_assurances session_mfa_assurances_reject_truncate],
      %w[user_employee_links user_employee_links_reject_truncate]
    ]
  end
end
