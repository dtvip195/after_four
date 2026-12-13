require "rails_helper"

RSpec.describe "Daily Closing API", type: :request do
  self.use_transactional_tests = false

  let(:organization) { create(:organization_record) }
  let(:brand) { create(:brand_record, organization: organization) }
  let(:branch) do
    create(
      :branch_record,
      brand: brand,
      timezone_name: "Asia/Ho_Chi_Minh",
      platform_status: "active"
    )
  end
  let(:approver) { create(:identity_user_record, organization_id: organization.id) }
  let(:password) { "correct horse battery staple" }
  let(:owner) do
    create(
      :identity_user_record,
      organization_id: organization.id,
      username: "daily-closing-owner",
      password: password,
      password_confirmation: password
    )
  end
  let(:now) { Time.now.utc.change(usec: 0) }
  let(:operating_day) { now.in_time_zone(branch.timezone_name).to_date - 1 }
  let(:source_time) do
    Time.find_zone!(branch.timezone_name).local(
      operating_day.year, operating_day.month, operating_day.day, 12, 0, 0
    ).utc
  end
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
    truncate_guards.each do |table, trigger|
      connection.execute("ALTER TABLE public.#{table} DISABLE TRIGGER #{trigger}")
    end
    connection.execute("TRUNCATE TABLE public.audit_events, public.organizations CASCADE")
  ensure
    truncate_guards.reverse_each do |table, trigger|
      connection&.execute("ALTER TABLE public.#{table} ENABLE TRIGGER #{trigger}")
    end
  end

  it "persists an immutable final report from exact financial sources and replays it after reload" do
    cash_attempt, = create_settlement(method: "cash", amount: 50_000)
    bank_attempt, bank_payment, bank_order = create_settlement(
      method: "bank_transfer", amount: 80_000, refunded_amount: 10_000,
      idempotency_suffix: "bank"
    )
    create_successful_refund(order: bank_order, payment: bank_payment, amount: 10_000)
    cash_session = create_closed_cash_session(receipt_attempt: cash_attempt, receipt_amount: 50_000)
    cookie, csrf = sign_in(owner)
    grant_mfa(owner, "pos.reporting.daily_close.finalize")

    post finalization_path,
      params: { data: {} },
      headers: finalization_headers(cookie, csrf, "daily-close-final-request-0001"),
      as: :json

    expect(response).to have_http_status(:created), response.body
    attributes = response.parsed_body.dig("data", "attributes")
    report = attributes.fetch("latest")
    expect(report).to include(
      "operating_day" => operating_day.iso8601,
      "revision" => 1,
      "report_kind" => "final",
      "timezone_name" => "Asia/Ho_Chi_Minh",
      "cutoff_minutes" => 0,
      "blockers" => []
    )
    expect(report.fetch("totals")).to include(
      "gross_settled_sales" => money(130_000),
      "successful_refunds" => money(10_000),
      "net_settled_sales" => money(120_000),
      "cash_receipts" => money(50_000),
      "verified_bank_receipts" => money(80_000),
      "bank_refund_payouts" => money(10_000),
      "cash_movement_receipts" => money(50_000),
      "drawer_closing_expected" => money(2_050_000),
      "drawer_closing_actual" => money(2_050_000),
      "drawer_variance" => money(0)
    )
    expect(report.fetch("source_references")).to include(
      "successful_payment_attempt_ids" => contain_exactly(cash_attempt.id, bank_attempt.id),
      "successful_refund_ids" => contain_exactly(
        Payments::Infrastructure::Persistence::RefundRecord.last.id
      ),
      "cash_session_ids" => [ cash_session.id ]
    )
    expect(report.fetch("source_revision_digest")).to match(/\A[0-9a-f]{64}\z/)

    report_id = report.fetch("id")
    persisted = Reporting::Infrastructure::Persistence::DailyClosingReportRecord.find(report_id)
    expect { persisted.update!(revision: 99) }
      .to raise_error(ActiveRecord::StatementInvalid, /Daily Closing history is immutable/)
    expect { persisted.destroy! }
      .to raise_error(ActiveRecord::StatementInvalid, /Daily Closing history is immutable/)

    post finalization_path,
      params: { data: {} },
      headers: finalization_headers(cookie, csrf, "daily-close-final-request-0001"),
      as: :json
    expect(response).to have_http_status(:ok), response.body
    expect(response.headers.fetch("Idempotent-Replayed")).to eq("true")
    expect(response.parsed_body.dig("data", "attributes", "latest", "id")).to eq(report_id)
    expect(Reporting::Infrastructure::Persistence::DailyClosingReportRecord.count).to eq(1)

    grant_mfa(owner, "pos.reporting.daily_close.read")
    get closing_path, params: { operating_day: operating_day.iso8601 }, headers: { "Cookie" => cookie }
    expect(response).to have_http_status(:ok), response.body
    expect(response.parsed_body.dig("data", "attributes", "latest", "id")).to eq(report_id)

    other_organization = create(:organization_record)
    other_brand = create(:brand_record, organization: other_organization)
    other_branch = create(:branch_record, brand: other_brand)
    get "/api/v1/branches/#{other_branch.id}/daily-closing",
      params: { operating_day: operating_day.iso8601 }, headers: { "Cookie" => cookie }
    expect(response).to have_http_status(:not_found)
  end

  it "allows provisional inspection but blocks finalization for open custody and unknown outcomes" do
    create_open_cash_session
    create_unknown_attempt
    cookie, csrf = sign_in(owner)
    grant_mfa(owner, "pos.reporting.daily_close.prepare")

    post provisional_path,
      params: { data: {} },
      headers: mutation_headers(cookie, csrf).merge(
        "Idempotency-Key" => "daily-close-provisional-blocked-0001"
      ),
      as: :json

    expect(response).to have_http_status(:created), response.body
    expect(response.parsed_body.dig("data", "attributes", "latest", "report_kind"))
      .to eq("provisional")
    blocker_codes = response.parsed_body
      .dig("data", "attributes", "latest", "blockers")
      .pluck("code")
    expect(blocker_codes).to include("cash_session_open", "payment_outcome_unknown")

    grant_mfa(owner, "pos.reporting.daily_close.finalize")
    post finalization_path,
      params: { data: {} },
      headers: finalization_headers(cookie, csrf, "daily-close-final-blocked-0001"),
      as: :json
    expect(response).to have_http_status(:conflict), response.body
    expect(response.parsed_body.dig("error", "code")).to eq("daily_closing_blocked")
    expect(Reporting::Infrastructure::Persistence::DailyClosingReportRecord.count).to eq(1)
  end

  it "keeps finalization safe when it races closure of outstanding cash custody" do
    session = create_open_cash_session
    cookie, csrf = sign_in(owner)
    grant_mfa(owner, "pos.cash.sessions.count")
    post "/api/v1/branches/#{branch.id}/cash-session/counts",
      params: { data: { actual_amount: 2_000_000 } },
      headers: mutation_headers(cookie, csrf).merge(
        "Idempotency-Key" => "daily-close-race-cash-count"
      ),
      as: :json
    expect(response).to have_http_status(:created), response.body

    grant_mfa(owner, "pos.cash.sessions.close")
    grant_mfa(owner, "pos.reporting.daily_close.finalize")
    ready = Queue.new
    start = Queue.new
    close_worker = Thread.new do
      integration = ActionDispatch::Integration::Session.new(Rails.application)
      ready << true
      start.pop
      integration.post(
        "/api/v1/branches/#{branch.id}/cash-session/closes",
        params: {},
        headers: mutation_headers(cookie, csrf).merge(
          "Idempotency-Key" => "daily-close-race-cash-close"
        ),
        as: :json
      )
      [ integration.response.status, integration.response.parsed_body ]
    ensure
      ActiveRecord::Base.connection_pool.release_connection
    end
    finalization_worker = Thread.new do
      integration = ActionDispatch::Integration::Session.new(Rails.application)
      ready << true
      start.pop
      integration.post(
        finalization_path,
        params: { data: {} },
        headers: finalization_headers(cookie, csrf, "daily-close-race-finalize"),
        as: :json
      )
      [ integration.response.status, integration.response.parsed_body ]
    ensure
      ActiveRecord::Base.connection_pool.release_connection
    end
    2.times { ready.pop }
    2.times { start << true }

    close_status, close_body = close_worker.value
    finalization_status, finalization_body = finalization_worker.value
    expect(close_status).to eq(201), close_body.inspect
    expect([ 201, 409 ]).to include(finalization_status), finalization_body.inspect
    if finalization_status == 409
      expect(finalization_body.dig("error", "code")).to eq("daily_closing_blocked")
    else
      expect(finalization_body.dig("data", "attributes", "latest", "blockers")).to eq([])
    end
    expect(session.reload.status).to eq("closed")

    post finalization_path,
      params: { data: {} },
      headers: finalization_headers(cookie, csrf, "daily-close-after-race-finalize"),
      as: :json
    expect(response.status).to be_in([ 200, 201 ]), response.body
    expect(response.parsed_body.dig("data", "attributes", "latest", "blockers")).to eq([])
    expect(
      Reporting::Infrastructure::Persistence::DailyClosingReportRecord.where.not(
        report_kind: "provisional"
      ).count
    ).to eq(1)
  ensure
    close_worker&.join(5)
    finalization_worker&.join(5)
  end

  it "fails closed when cash settlement and the immutable cash ledger do not reconcile" do
    create_settlement(method: "cash", amount: 35_000, idempotency_suffix: "unlinked-cash")
    cookie, csrf = sign_in(owner)
    grant_mfa(owner, "pos.reporting.daily_close.prepare")

    post provisional_path,
      params: { data: {} },
      headers: mutation_headers(cookie, csrf).merge(
        "Idempotency-Key" => "daily-close-cash-mismatch-0001"
      ),
      as: :json

    expect(response).to have_http_status(:created), response.body
    blockers = response.parsed_body.dig("data", "attributes", "latest", "blockers")
    expect(blockers).to include("code" => "cash_receipt_ledger_mismatch", "count" => 1)
  end

  it "appends a linked correction when a late authoritative settlement changes a finalized day" do
    create_settlement(method: "bank_transfer", amount: 60_000, idempotency_suffix: "initial")
    cookie, csrf = sign_in(owner)
    grant_mfa(owner, "pos.reporting.daily_close.finalize")
    post finalization_path,
      params: { data: {} },
      headers: finalization_headers(cookie, csrf, "daily-close-initial-final-0001"),
      as: :json
    expect(response).to have_http_status(:created), response.body
    final_id = response.parsed_body.dig("data", "attributes", "latest", "id")

    create_settlement(method: "bank_transfer", amount: 20_000, idempotency_suffix: "late")
    post finalization_path,
      params: { data: {} },
      headers: finalization_headers(cookie, csrf, "daily-close-correction-0001"),
      as: :json

    expect(response).to have_http_status(:created), response.body
    correction = response.parsed_body.dig("data", "attributes", "latest")
    expect(correction).to include(
      "revision" => 2,
      "report_kind" => "correction",
      "supersedes_report_id" => final_id
    )
    expect(correction.dig("totals", "gross_settled_sales")).to eq(money(80_000))
    expect(response.parsed_body.dig("data", "attributes", "history").map { |item| item["id"] })
      .to eq([ final_id, correction.fetch("id") ])
    expect(Reporting::Infrastructure::Persistence::DailyClosingReportRecord.count).to eq(2)
  end

  private

  def create_settlement(method:, amount:, refunded_amount: 0, idempotency_suffix: SecureRandom.hex(4))
    order = nil
    payment = nil
    attempt = nil
    Orders::Infrastructure::Persistence::OrderRecord.transaction do
      order = create_order_with_item(amount: amount, idempotency_suffix: idempotency_suffix)
      payment = Payments::Infrastructure::Persistence::PaymentRecord.create!(
        order_id: order.id,
        funding_status: refunded_amount.positive? ? "partially_refunded" : "fully_paid",
        attempt_activity: "idle",
        target_amount: amount,
        successful_amount: amount,
        refunded_amount: refunded_amount,
        currency_code: "VND",
        fully_settled_at: source_time,
        created_at: source_time - 1.minute,
        updated_at: source_time
      )
      attempt = Payments::Infrastructure::Persistence::PaymentAttemptRecord.create!(
        payment_id: payment.id,
        method: method,
        status: "succeeded",
        requested_amount: amount,
        confirmed_amount: amount,
        currency_code: "VND",
        idempotency_key: "daily-close-attempt-#{idempotency_suffix}",
        confirmed_by_actor_id: owner.id,
        confirmed_at: source_time,
        created_at: source_time - 1.minute,
        updated_at: source_time
      )
    end
    [ attempt, payment, order ]
  end

  def create_successful_refund(order:, payment:, amount:)
    Payments::Infrastructure::Persistence::RefundRecord.create!(
      id: SecureRandom.uuid,
      organization_id: organization.id,
      branch_id: branch.id,
      order_id: order.id,
      payment_id: payment.id,
      amount: amount,
      currency_code: "VND",
      refund_method: "bank_transfer_manual",
      status: "succeeded",
      request_idempotency_key: "daily-close-refund-#{SecureRandom.hex(4)}",
      requested_by_actor_id: owner.id,
      requested_at: source_time + 30.minutes,
      approved_at: source_time + 31.minutes,
      succeeded_at: source_time + 32.minutes,
      created_at: source_time + 30.minutes,
      updated_at: source_time + 32.minutes
    )
  end

  def create_closed_cash_session(receipt_attempt:, receipt_amount:)
    drawer = create_drawer
    session = CashManagement::Infrastructure::Persistence::CashSessionRecord.create!(
      id: SecureRandom.uuid,
      organization_id: organization.id,
      branch_id: branch.id,
      cash_drawer_id: drawer.id,
      operating_day: operating_day,
      sequence: 1,
      status: "closed",
      custodian_actor_id: owner.id,
      opening_expected_amount: 2_000_000,
      opening_counted_amount: 2_000_000,
      closing_expected_amount: 2_000_000 + receipt_amount,
      closing_counted_amount: 2_000_000 + receipt_amount,
      variance_amount: 0,
      opened_at: source_time - 2.hours,
      counted_at: source_time + 5.hours,
      closed_by_actor_id: owner.id,
      closed_at: source_time + 5.hours,
      open_idempotency_key: "daily-close-cash-open-#{SecureRandom.hex(4)}",
      close_idempotency_key: "daily-close-cash-close-#{SecureRandom.hex(4)}",
      created_at: source_time - 2.hours,
      updated_at: source_time + 5.hours
    )
    CashManagement::Infrastructure::Persistence::CashMovementRecord.create!(
      id: SecureRandom.uuid,
      organization_id: organization.id,
      branch_id: branch.id,
      cash_session_id: session.id,
      movement_type: "customer_receipt",
      direction: 1,
      amount: receipt_amount,
      currency_code: "VND",
      source_type: "payment_attempt",
      source_id: receipt_attempt.id,
      actor_id: owner.id,
      occurred_at: source_time,
      created_at: source_time
    )
    session
  end

  def create_open_cash_session
    CashManagement::Infrastructure::Persistence::CashSessionRecord.create!(
      id: SecureRandom.uuid,
      organization_id: organization.id,
      branch_id: branch.id,
      cash_drawer_id: create_drawer.id,
      operating_day: operating_day,
      sequence: 1,
      status: "open",
      custodian_actor_id: owner.id,
      opening_expected_amount: 2_000_000,
      opening_counted_amount: 2_000_000,
      opened_at: source_time - 2.hours,
      open_idempotency_key: "daily-close-open-blocker",
      created_at: source_time - 2.hours,
      updated_at: source_time - 2.hours
    )
  end

  def create_drawer
    CashManagement::Infrastructure::Persistence::CashDrawerRecord.create!(
      id: SecureRandom.uuid,
      organization_id: organization.id,
      branch_id: branch.id,
      code: "SHARED",
      currency_code: "VND",
      status: "active"
    )
  end

  def create_unknown_attempt
    Orders::Infrastructure::Persistence::OrderRecord.transaction do
      order = create_order_with_item(amount: 25_000, idempotency_suffix: "unknown")
      payment = Payments::Infrastructure::Persistence::PaymentRecord.create!(
        order_id: order.id,
        funding_status: "unpaid",
        attempt_activity: "reconciliation_required",
        target_amount: 25_000,
        successful_amount: 0,
        refunded_amount: 0,
        currency_code: "VND",
        created_at: source_time - 1.minute,
        updated_at: source_time
      )
      Payments::Infrastructure::Persistence::PaymentAttemptRecord.create!(
        payment_id: payment.id,
        method: "bank_transfer",
        status: "unknown",
        requested_amount: 25_000,
        currency_code: "VND",
        idempotency_key: "daily-close-unknown-attempt",
        created_at: source_time,
        updated_at: source_time
      )
    end
  end

  def create_order_with_item(amount:, idempotency_suffix:)
    order = Orders::Infrastructure::Persistence::OrderRecord.create!(
      branch_id: branch.id,
      created_by_actor_id: owner.id,
      order_number: "AF-CLOSE-#{SecureRandom.hex(4).upcase}",
      channel: "takeaway",
      status: "confirmed",
      total_amount: amount,
      currency_code: "VND",
      creation_idempotency_key: "daily-close-order-#{idempotency_suffix}",
      creation_request_fingerprint: Digest::SHA256.hexdigest(idempotency_suffix),
      confirmed_at: source_time - 1.minute,
      payment_expires_at: source_time + 10.minutes,
      created_at: source_time - 5.minutes,
      updated_at: source_time
    )
    Orders::Infrastructure::Persistence::OrderItemRecord.create!(
      order_id: order.id,
      category_id: SecureRandom.uuid,
      category_name_snapshot: "Coffee",
      product_id: SecureRandom.uuid,
      product_name_snapshot: "Daily Close Fixture",
      variant_id: SecureRandom.uuid,
      variant_name_snapshot: "Regular",
      modifier_snapshot: [],
      price_version_id: SecureRandom.uuid,
      publication_decision_reference: SecureRandom.uuid,
      unit_price_amount: amount,
      quantity: 1,
      line_total_amount: amount,
      currency_code: "VND",
      menu_revision: 1,
      quote_evaluated_at: source_time - 5.minutes,
      quote_accepted_at: source_time - 5.minutes,
      quote_evidence_fingerprint: Digest::SHA256.hexdigest("quote-#{idempotency_suffix}"),
      confirmed_at: source_time - 1.minute,
      created_at: source_time - 5.minutes,
      updated_at: source_time
    )
    order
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

  def grant_mfa(user, action_code)
    session = Identity::Infrastructure::Persistence::AuthenticationSessionRecord.find_by!(user_id: user.id)
    Identity::Infrastructure::Persistence::SessionMfaAssuranceRecord.create!(
      session_id: session.id,
      user_id: user.id,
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

  def finalization_headers(cookie, csrf, idempotency_key)
    intent = action_intent(
      resource_type: "daily_closing",
      resource_reference: operating_day.iso8601,
      decision: "finalize"
    )
    mutation_headers(cookie, csrf).merge(
      grant_action_assurance(
        user: owner,
        branch: branch,
        action_code: "pos.reporting.daily_close.finalize",
        intent: intent,
        evaluated_at: now
      ),
      "Idempotency-Key" => idempotency_key
    )
  end

  def money(amount)
    { "amount" => amount.to_s, "currency" => "VND" }
  end

  def closing_path
    "/api/v1/branches/#{branch.id}/daily-closing"
  end

  def provisional_path
    "#{closing_path}/provisional?operating_day=#{operating_day.iso8601}"
  end

  def finalization_path
    "#{closing_path}/finalization?operating_day=#{operating_day.iso8601}"
  end

  def truncate_guards
    [
      %w[audit_events audit_events_reject_truncate],
      %w[bank_transfer_beneficiary_configurations bank_beneficiary_configurations_reject_truncate],
      %w[business_action_assurances business_action_assurances_reject_truncate],
      %w[business_authentication_events business_authentication_events_reject_truncate],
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
