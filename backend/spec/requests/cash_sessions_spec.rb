require "rails_helper"

RSpec.describe "Cash Session API", type: :request do
  self.use_transactional_tests = false

  let(:brand) { create(:brand_record) }
  let(:branch) { create(:branch_record, brand: brand, timezone_name: "Asia/Ho_Chi_Minh") }
  let(:approver) { create(:identity_user_record, brand_id: brand.id) }
  let(:password) { "correct horse battery staple" }
  let(:owner) do
    create(
      :identity_user_record,
      brand_id: brand.id,
      username: "cash-session-owner",
      password: password,
      password_confirmation: password
    )
  end
  let(:now) { Time.now.utc.change(usec: 0) }
  let!(:workforce_membership) do
    create_permission_profile_membership(user: owner, branch:)
  end

  after do
    connection = ActiveRecord::Base.connection
    truncate_guards.each { |table, trigger| connection.execute("ALTER TABLE public.#{table} DISABLE TRIGGER #{trigger}") }
    connection.execute("TRUNCATE TABLE public.audit_events, public.brands CASCADE")
  ensure
    truncate_guards.reverse_each do |table, trigger|
      connection&.execute("ALTER TABLE public.#{table} ENABLE TRIGGER #{trigger}")
    end
  end

  it "opens, counts, retains a variance, requires an explicit disposition grant, and closes" do
    cookie, csrf = sign_in_owner
    grant_workforce_capability("pos.cash.sessions.open")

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

    grant_workforce_capability("pos.cash.sessions.count")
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

    grant_workforce_capability("pos.cash.sessions.close")
    post "#{session_path}/closes", params: {},
      headers: mutation_headers(cookie, csrf).merge("Idempotency-Key" => "cash-close-blocked-0001"),
      as: :json
    expect(response).to have_http_status(:conflict)
    expect(response.parsed_body.dig("error", "code")).to eq("cash_disposition_required")

    grant_workforce_capability("pos.cash.discrepancies.dispose")
    post "#{session_path}/discrepancy-dispositions",
      params: {
        data: {
          classification: "custody_exception",
          reason: "Authorized review retained the discrepancy"
        }
      },
      headers: mutation_headers(cookie, csrf).merge(
        "Idempotency-Key" => "cash-disposition-request-0001"
      ),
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

  it "reconciles committed mobile open and count commands without replaying cash mutations" do
    post "/api/v1/mobile/session",
      params: { brand_id: brand.id, username: owner.username, password: password },
      as: :json
    expect(response).to have_http_status(:created), response.body
    token = response.parsed_body.dig("session", "token")
    select_permission_profile_branch_with_bearer(membership: workforce_membership, token:)
    authorization = { "Authorization" => "Bearer #{token}" }
    grant_workforce_capability("pos.cash.sessions.open")
    grant_workforce_capability("pos.cash.sessions.count")
    grant_workforce_capability("pos.catalog.menu.read")

    open_key = "mobile-cash-reconcile-open-001"
    post sessions_path,
      params: { data: { opening_amount: "2000000" } },
      headers: authorization.merge("Idempotency-Key" => open_key),
      as: :json
    expect(response).to have_http_status(:created), response.body
    cash_session_id = response.parsed_body.dig("data", "id")

    post "/api/v1/branches/#{branch.id}/mobile-command-reconciliations",
      params: { data: { commands: [ {
        intent_id: "intent-cash-open-1",
        operation: "cash.session.open",
        target: { kind: "branch", branch_id: branch.id },
        idempotency_key: open_key
      } ] } },
      headers: authorization,
      as: :json
    expect(response).to have_http_status(:ok), response.body
    expect(response.parsed_body.dig("data", 0, "attributes", "resource")).to include(
      "type" => "cash_session", "id" => cash_session_id
    )

    count_key = "mobile-cash-reconcile-count-001"
    post "#{session_path}/counts",
      params: { data: { actual_amount: "2000000" } },
      headers: authorization.merge("Idempotency-Key" => count_key),
      as: :json
    expect(response).to have_http_status(:created), response.body

    post "/api/v1/branches/#{branch.id}/mobile-command-reconciliations",
      params: { data: { commands: [ {
        intent_id: "intent-cash-count-1",
        operation: "cash.session.count",
        target: { kind: "cash_session", cash_session_id: cash_session_id },
        idempotency_key: count_key
      } ] } },
      headers: authorization,
      as: :json
    expect(response).to have_http_status(:ok), response.body
    expect(response.parsed_body.dig("data", 0, "attributes", "outcome")).to eq("committed")
    expect(CashManagement::Infrastructure::Persistence::CashSessionRecord.where(id: cash_session_id).count).to eq(1)
    expect(CashManagement::Infrastructure::Persistence::CashCountRecord.where(
      cash_session_id:, idempotency_key: count_key
    ).count).to eq(1)
  end

  it "prevents a second active Session and conceals another Branch" do
    cookie, csrf = sign_in_owner
    grant_workforce_capability("pos.cash.sessions.open")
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

    other_brand = create(:brand_record)
    other_branch = create(:branch_record, brand: other_brand)
    get "/api/v1/branches/#{other_branch.id}/cash-session", headers: { "Cookie" => cookie }
    expect(response).to have_http_status(:not_found)
  end

  it "preserves a canonical decimal-string amount beyond JavaScript's safe integer range" do
    cookie, csrf = sign_in_owner
    grant_workforce_capability("pos.cash.sessions.open")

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
    grant_workforce_capability("pos.cash.sessions.open")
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

    grant_workforce_capability("pos.cash.sessions.count")
    count_key = "cash-terminal-replay-count-0001"
    post "#{session_path}/counts",
      params: { data: { actual_amount: "2000000" } },
      headers: headers.merge("Idempotency-Key" => count_key),
      as: :json
    expect(response).to have_http_status(:created), response.body

    grant_workforce_capability("pos.cash.sessions.close")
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
    grant_workforce_capability("pos.cash.sessions.open")
    post sessions_path,
      params: { data: { opening_amount: "2000000" } },
      headers: mutation_headers(cookie, csrf).merge(
        "Idempotency-Key" => "cash-source-replay-open-0001"
      ),
      as: :json
    expect(response).to have_http_status(:created), response.body

    source_id = SecureRandom.uuid
    inputs = {
      brand_id: brand.id,
      branch_id: branch.id,
      actor_id: owner.id,
      movement_type: "customer_receipt",
      amount: 50_000,
      source_type: "payment_attempt",
      source_id: source_id,
      evidence_digest: nil,
      occurred_at: now,
      authority_kind: :permission_profile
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

  it "hands custody to another Staff actor and executes one explicitly authorized top-up" do
    staff = create_branch_staff
    owner_cookie, owner_csrf = sign_in_owner
    grant_workforce_capability("pos.cash.sessions.open")
    post sessions_path,
      params: { data: { opening_amount: 2_000_000 } },
      headers: mutation_headers(owner_cookie, owner_csrf).merge(
        "Idempotency-Key" => "cash-handover-open-request"
      ),
      as: :json
    expect(response).to have_http_status(:created), response.body

    grant_workforce_capability("pos.cash.sessions.handover")
    post "#{session_path}/handovers",
      params: { data: { incoming_actor_id: staff.id, actual_amount: 2_000_000 } },
      headers: mutation_headers(owner_cookie, owner_csrf).merge(
        "Idempotency-Key" => "cash-handover-request-0001"
      ),
      as: :json
    expect(response).to have_http_status(:created), response.body
    handover_id = response.parsed_body.dig("data", "attributes", "pending_handover", "id")

    start_separate_brand_operational_browser
    staff_cookie, staff_csrf = sign_in(staff)
    post "/api/v1/branches/#{branch.id}/cash-handovers/#{handover_id}/acceptances",
      params: {},
      headers: mutation_headers(staff_cookie, staff_csrf).merge(
        "Idempotency-Key" => "cash-handover-accept-0001"
      ),
      as: :json
    expect(response).to have_http_status(:created), response.body
    expect(response.parsed_body.dig("data", "attributes", "custodian_actor_id")).to eq(staff.id)

    grant_workforce_capability("pos.cash.movements.authorize")
    digest = Digest::SHA256.hexdigest("Authorized top-up approval evidence")
    movement_data = {
      movement_type: "top_up",
      direction: 1,
      amount: 100_000,
      source_classification: "approved_float_increase",
      reason: "Authorized additional operating float",
      evidence_digest: digest
    }
    movement_headers = mutation_headers(owner_cookie, owner_csrf).merge(
      "Idempotency-Key" => "cash-top-up-approval-0001"
    )
    post "#{session_path}/movement-authorizations",
      params: { data: movement_data },
      headers: movement_headers, as: :json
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

  it "serializes simultaneous exact handover acceptances into one successor Session" do
    staff = create_branch_staff
    owner_cookie, owner_csrf = sign_in_owner
    grant_workforce_capability("pos.cash.sessions.open")
    post sessions_path,
      params: { data: { opening_amount: 2_000_000 } },
      headers: mutation_headers(owner_cookie, owner_csrf).merge(
        "Idempotency-Key" => "cash-concurrent-handover-open"
      ),
      as: :json
    expect(response).to have_http_status(:created), response.body
    outgoing_session_id = response.parsed_body.dig("data", "id")

    grant_workforce_capability("pos.cash.sessions.handover")
    post "#{session_path}/handovers",
      params: { data: { incoming_actor_id: staff.id, actual_amount: 2_000_000 } },
      headers: mutation_headers(owner_cookie, owner_csrf).merge(
        "Idempotency-Key" => "cash-concurrent-handover-request"
      ),
      as: :json
    expect(response).to have_http_status(:created), response.body
    handover_id = response.parsed_body.dig("data", "attributes", "pending_handover", "id")

    start_separate_brand_operational_browser
    staff_cookie, staff_csrf = sign_in(staff)
    acceptance_headers = 2.times.map do
      mutation_headers(staff_cookie, staff_csrf).merge(
        "Idempotency-Key" => "cash-concurrent-handover-accept"
      )
    end
    results = race_json_posts(
      path: "/api/v1/branches/#{branch.id}/cash-handovers/#{handover_id}/acceptances",
      params: {},
      headers: acceptance_headers
    )

    expect(results.map(&:first)).to include(201)
    expect(results.map(&:first) - [ 201, 409 ]).to be_empty
    expect(results.select { |status, _body| status == 409 }.map { |_status, body| body.dig("error", "code") })
      .to all(eq("concurrent_modification"))
    post "/api/v1/branches/#{branch.id}/cash-handovers/#{handover_id}/acceptances",
      params: {},
      headers: acceptance_headers.first,
      as: :json
    expect(response).to have_http_status(:created), response.body
    handover = CashManagement::Infrastructure::Persistence::CashHandoverRecord.find(handover_id)
    expect(handover).to have_attributes(status: "accepted", incoming_actor_id: staff.id)
    expect(
      CashManagement::Infrastructure::Persistence::CashSessionRecord.where(
        previous_cash_session_id: outgoing_session_id
      ).count
    ).to eq(1)
    expect(
      CashManagement::Infrastructure::Persistence::CashCountRecord.where(
        cash_session_id: handover.incoming_cash_session_id,
        count_type: "opening"
      ).count
    ).to eq(1)
  end

  it "serializes concurrent exact movement executions into one immutable movement" do
    staff = create_branch_staff
    owner_cookie, owner_csrf = sign_in_owner
    grant_workforce_capability("pos.cash.sessions.open")
    post sessions_path,
      params: { data: { opening_amount: 2_000_000 } },
      headers: mutation_headers(owner_cookie, owner_csrf).merge(
        "Idempotency-Key" => "cash-concurrent-movement-open"
      ),
      as: :json
    expect(response).to have_http_status(:created), response.body

    grant_workforce_capability("pos.cash.sessions.handover")
    post "#{session_path}/handovers",
      params: { data: { incoming_actor_id: staff.id, actual_amount: 2_000_000 } },
      headers: mutation_headers(owner_cookie, owner_csrf).merge(
        "Idempotency-Key" => "cash-concurrent-movement-handover"
      ),
      as: :json
    expect(response).to have_http_status(:created), response.body
    handover_id = response.parsed_body.dig("data", "attributes", "pending_handover", "id")
    start_separate_brand_operational_browser
    staff_cookie, staff_csrf = sign_in(staff)
    post "/api/v1/branches/#{branch.id}/cash-handovers/#{handover_id}/acceptances",
      params: {},
      headers: mutation_headers(staff_cookie, staff_csrf).merge(
        "Idempotency-Key" => "cash-concurrent-movement-handover-accept"
      ),
      as: :json
    expect(response).to have_http_status(:created), response.body

    movement_data = {
      movement_type: "top_up",
      direction: 1,
      amount: 100_000,
      source_classification: "approved_float_increase",
      reason: "Authorized one concurrent movement rehearsal",
      evidence_digest: Digest::SHA256.hexdigest("concurrent movement approval")
    }
    grant_workforce_capability("pos.cash.movements.authorize")
    post "#{session_path}/movement-authorizations",
      params: { data: movement_data },
      headers: mutation_headers(owner_cookie, owner_csrf).merge(
        "Idempotency-Key" => "cash-concurrent-movement-authorize"
      ),
      as: :json
    expect(response).to have_http_status(:created), response.body
    authorization_id = response.parsed_body.dig("data", "id")

    execution_data = { evidence_digest: Digest::SHA256.hexdigest("concurrent movement execution") }
    execution_headers = 2.times.map do
      mutation_headers(staff_cookie, staff_csrf).merge(
        "Idempotency-Key" => "cash-concurrent-movement-execute"
      )
    end
    results = race_json_posts(
      path: "/api/v1/branches/#{branch.id}/cash-movement-authorizations/#{authorization_id}/executions",
      params: { data: execution_data },
      headers: execution_headers
    )

    expect(results.map(&:first)).to include(201)
    expect(results.map(&:first) - [ 201, 409 ]).to be_empty
    expect(results.select { |status, _body| status == 409 }.map { |_status, body| body.dig("error", "code") })
      .to all(eq("concurrent_modification"))
    post "/api/v1/branches/#{branch.id}/cash-movement-authorizations/#{authorization_id}/executions",
      params: { data: execution_data },
      headers: execution_headers.first,
      as: :json
    expect(response).to have_http_status(:created), response.body
    expect(
      CashManagement::Infrastructure::Persistence::CashMovementRecord.where(
        source_type: "cash_movement_authorization",
        source_id: authorization_id
      ).count
    ).to eq(1)
    expect(
      CashManagement::Infrastructure::Persistence::CashMovementAuthorizationRecord.find(
        authorization_id
      )
    ).to have_attributes(status: "executed", executed_by_actor_id: staff.id)
  end

  it "force-closes with immutable variance evidence and permits later authorized disposition" do
    cookie, csrf = sign_in_owner
    grant_workforce_capability("pos.cash.sessions.open")
    post sessions_path,
      params: { data: { opening_amount: 2_000_000 } },
      headers: mutation_headers(cookie, csrf).merge("Idempotency-Key" => "force-close-open-0001"),
      as: :json
    session_id = response.parsed_body.dig("data", "id")

    grant_workforce_capability("pos.cash.sessions.force_close")
    force_close_data = { "actual_amount" => 1_990_000,
                         "reason" => "Custodian unavailable during recovery" }
    post "#{session_path}/forced-closes",
      params: { data: force_close_data },
      headers: mutation_headers(cookie, csrf).merge(
        "Idempotency-Key" => "force-close-request-0001"
      ),
      as: :json
    expect(response).to have_http_status(:created), response.body
    expect(response.parsed_body.dig("data", "attributes")).to include(
      "status" => "closed",
      "forced_close" => true,
      "variance" => { "amount" => "-10000", "currency" => "VND" }
    )

    grant_workforce_capability("pos.cash.discrepancies.dispose")
    recovery_reason = "Authorized review of recovery count"
    post "#{session_path}/discrepancy-dispositions",
      params: { data: { classification: "custody_exception", reason: recovery_reason } },
      headers: mutation_headers(cookie, csrf).merge(
        "Idempotency-Key" => "force-close-disposition-0001"
      ),
      as: :json
    expect(response).to have_http_status(:created), response.body
    expect(CashManagement::Infrastructure::Persistence::CashSessionRecord.find(session_id))
      .to have_attributes(status: "closed", discrepancy_disposition: "custody_exception")
  end

  it "reuses an existing open discrepancy when force-closing a session" do
    cookie, csrf = sign_in_owner
    grant_workforce_capability("pos.cash.sessions.open")
    post sessions_path,
      params: { data: { opening_amount: 2_000_000 } },
      headers: mutation_headers(cookie, csrf).merge("Idempotency-Key" => "force-close-existing-open-0001"),
      as: :json
    expect(response).to have_http_status(:created), response.body

    grant_workforce_capability("pos.cash.sessions.count")
    post "#{session_path}/counts",
      params: { data: { actual_amount: 1_990_000, reason: "Kiểm đếm trước khi thu hồi ca" } },
      headers: mutation_headers(cookie, csrf).merge("Idempotency-Key" => "force-close-existing-count-0001"),
      as: :json
    expect(response).to have_http_status(:created), response.body
    expect(CashManagement::Infrastructure::Persistence::CashDiscrepancyRecord.where(status: "open").count).to eq(1)

    grant_workforce_capability("pos.cash.sessions.force_close")
    post "#{session_path}/forced-closes",
      params: { data: { actual_amount: 1_980_000, reason: "Thu hồi ca trong lúc đối soát" } },
      headers: mutation_headers(cookie, csrf).merge("Idempotency-Key" => "force-close-existing-open-0002"),
      as: :json
    expect(response).to have_http_status(:created), response.body
    expect(CashManagement::Infrastructure::Persistence::CashDiscrepancyRecord.where(status: "open").count).to eq(1)
    expect(CashManagement::Infrastructure::Persistence::CashDiscrepancyRecord.where(status: "open").first)
      .to have_attributes(kind: "forced_close", variance_amount: -20_000)
  end

  private

  def sign_in_owner
    post "/api/v1/auth/session",
      params: { brand_id: brand.id, username: owner.username, password: password },
      headers: { "Origin" => "http://localhost:5173" }
    expect(response).to have_http_status(:created)
    cookie = session_cookie_from(response)
    csrf = response.parsed_body.dig("session", "csrf_token")
    select_permission_profile_branch(membership: workforce_membership, csrf_token: csrf, cookie:)
    [ cookie, csrf ]
  end

  def sign_in(user)
    post "/api/v1/auth/session",
      params: { brand_id: brand.id, username: user.username, password: password },
      headers: { "Origin" => "http://localhost:5173" }
    expect(response).to have_http_status(:created), response.body
    cookie = session_cookie_from(response)
    csrf = response.parsed_body.dig("session", "csrf_token")
    membership = AccessControl::Infrastructure::Persistence::WorkforceBranchMembershipRecord.find_by!(
      user_id: user.id,
      branch_id: branch.id,
      status: "active"
    )
    select_permission_profile_branch(membership:, csrf_token: csrf, cookie:)
    [ cookie, csrf ]
  end

  def create_branch_staff
    staff = create(
      :identity_user_record,
      brand_id: brand.id,
      username: "cash-session-staff",
      password: password,
      password_confirmation: password
    )
    employee = Workforce::Infrastructure::Persistence::EmployeeRecord.create!(
      brand_id: brand.id
    )
    membership = create_permission_profile_membership(user: staff, branch:)
    %w[
      pos.cash.sessions.read pos.cash.sessions.handover pos.cash.movements.execute
    ].each do |capability|
      grant_permission_profile_capability(membership:, capability:)
    end
    Identity::Infrastructure::Persistence::UserEmployeeLinkRecord.create!(
      user_id: staff.id,
      employee_id: employee.id,
      brand_id: brand.id,
      effective_from: now - 1.hour,
      owner_approval_reference: SecureRandom.uuid,
      approved_by_user_id: owner.id
    )
    Workforce::Infrastructure::Persistence::EmployeeBranchAssignmentRecord.create!(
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

  def grant_workforce_capability(action_code)
    grant_permission_profile_capability(membership: workforce_membership, capability: action_code)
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
      %w[bank_transfer_beneficiary_configurations bank_beneficiary_configurations_reject_truncate],
      %w[employee_branch_assignments employee_branch_assignments_reject_truncate],
      %w[employees employees_reject_truncate],
      %w[brand_audit_events brand_audit_events_reject_truncate],
      %w[platform_administration_events platform_administration_events_reject_truncate],
      %w[user_employee_links user_employee_links_reject_truncate]
    ] + immutable_authority_truncate_guards
  end
end
