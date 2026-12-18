require "rails_helper"
require "open3"

RSpec.describe "POS Payment operations API", type: :request do
  self.use_transactional_tests = false

  let(:brand) { create(:brand_record) }
  let(:branch) { create(:branch_record, brand: brand) }
  let(:beneficiary_owner) do
    Identity::Infrastructure::Persistence::OwnerIdentityRecord.create!(
      owner_code: "pos-payment-beneficiary-owner",
      email: "pos-payment-beneficiary-owner@example.test",
      display_name: "POS Payment Beneficiary Owner",
      status: "active",
      activated_at: now
    )
  end
  let(:approver) do
    Identity::Infrastructure::Persistence::OwnerBrandAssignmentRecord.create!(
      owner_identity: beneficiary_owner,
      brand_id: brand.id,
      status: "active",
      assigned_at: now,
      assigned_by_type: "system_migration",
      assigned_by_id: SecureRandom.uuid
    )
  end
  let(:password) { "correct horse battery staple" }
  let(:owner) do
    create(
      :identity_user_record,
      brand_id: brand.id,
      username: "pos-payment-operations-owner",
      password: password,
      password_confirmation: password
    )
  end
  let(:reviewer) do
    create(
      :identity_user_record,
      brand_id: brand.id,
      username: "pos-payment-operations-reviewer",
      password: password,
      password_confirmation: password
    )
  end
  let(:now) { Time.now.utc.change(usec: 0) }
  let!(:workforce_membership) do
    create_permission_profile_membership(user: owner, branch:)
  end
  let!(:reviewer_workforce_membership) do
    create_permission_profile_membership(user: reviewer, branch:)
  end
  let!(:cash_drawer) do
    CashManagement::Infrastructure::Persistence::CashDrawerRecord.create!(
      id: SecureRandom.uuid,
      brand_id: brand.id,
      branch_id: branch.id,
      code: "SHARED",
      currency_code: "VND",
      status: "active"
    )
  end
  let!(:cash_session) do
    CashManagement::Infrastructure::Persistence::CashSessionRecord.create!(
      id: SecureRandom.uuid,
      brand_id: brand.id,
      branch_id: branch.id,
      cash_drawer_id: cash_drawer.id,
      operating_day: now.in_time_zone(branch.timezone_name).to_date,
      sequence: 1,
      status: "open",
      custodian_actor_id: owner.id,
      opening_expected_amount: 2_000_000,
      opening_counted_amount: 2_000_000,
      opened_at: now - 1.hour,
      open_idempotency_key: "payment-spec-cash-session-open"
    )
  end

  before do
    @original_beneficiary_key = ENV["AFTER_FOUR_BANK_BENEFICIARY_ENCRYPTION_KEY"]
    ENV["AFTER_FOUR_BANK_BENEFICIARY_ENCRYPTION_KEY"] = Base64.strict_encode64("b" * 32)
    PaymentComposition.beneficiary_configuration_administration.configure(
      brand_id: brand.id,
      branch_id: branch.id,
      owner_assignment_id: approver.id,
      bank_name: "Disposable Test Bank",
      account_holder: "DISPOSABLE TEST BENEFICIARY",
      account_number: "000011112222"
    )
  end

  after do
    ENV["AFTER_FOUR_BANK_BENEFICIARY_ENCRYPTION_KEY"] = @original_beneficiary_key
    connection = ActiveRecord::Base.connection
    truncate_guards.each do |table, trigger|
      connection.execute("ALTER TABLE public.#{table} DISABLE TRIGGER #{trigger}")
    end
    connection.execute(
      "TRUNCATE TABLE public.audit_events, public.outbox_events, public.brands, " \
        "public.owner_identities CASCADE"
    )
  ensure
    truncate_guards.reverse_each do |table, trigger|
      connection&.execute("ALTER TABLE public.#{table} ENABLE TRIGGER #{trigger}")
    end
  end

  it "confirms the locked server balance as cash and replays without a duplicate handoff" do
    order = create_confirmed_order
    cookie, csrf = sign_in_owner
    grant_workforce_capability("pos.payments.cash.confirm")
    headers = mutation_headers(cookie, csrf).merge(
      "Idempotency-Key" => "cash-confirmation-request-001"
    )

    post cash_confirmation_path(order), params: {}, headers: headers, as: :json

    expect(response).to have_http_status(:created), response.body
    expect(response.headers.fetch("Idempotent-Replayed")).to eq("false")
    expect(response.parsed_body.fetch("data")).to include(
      "type" => "payment_settlement",
      "attributes" => include(
        "order_id" => order.id,
        "method" => "cash",
        "funding_status" => "fully_paid",
        "attempt_activity" => "idle",
        "amount" => { "amount" => "120000", "currency" => "VND" },
        "attempt_status" => "succeeded",
        "preparation_status" => "pending"
      )
    )
    attempt_id = response.parsed_body.dig("data", "id")
    financial_audit = Platform::AuditEvidence::Infrastructure::Persistence::BrandEventRecord
      .find_by!(
        brand_id: brand.id,
        producer_key: "payments.pos_operations",
        event_type: "payments.settlement.confirmed",
        target_id: attempt_id
      )
    expect(financial_audit).to have_attributes(
      actor_user_id: owner.id,
      actor_session_id: be_present,
      correlation_id: be_present,
      outcome: "succeeded"
    )
    expect(financial_audit.metadata).to include(
      "branch_reference" => branch.id,
      "order_reference" => order.id,
      "method" => "cash",
      "amount" => 120_000,
      "currency_code" => "VND"
    )

    post cash_confirmation_path(order), params: {}, headers: headers, as: :json

    expect(response).to have_http_status(:ok), response.body
    expect(response.headers.fetch("Idempotent-Replayed")).to eq("true")
    expect(
      Payments::Infrastructure::Persistence::PaymentAttemptRecord.where(
        payment_id: payment_for(order).id,
        idempotency_key: "cash-confirmation-request-001"
      ).count
    ).to eq(1)
    expect(
      CashManagement::Infrastructure::Persistence::CashMovementRecord.where(
        source_type: "payment_attempt",
        source_id: attempt_id,
        cash_session_id: cash_session.id
      ).count
    ).to eq(1)
    expect(Preparation::Infrastructure::Persistence::DispatchRecord.where(order_id: order.id).count).to eq(1)
    dispatch = Preparation::Infrastructure::Persistence::DispatchRecord.find_by!(order_id: order.id)
    expect(
      OutboxEvent.where(
        event_type: "preparation.dispatch_requested",
        aggregate_id: dispatch.id
      ).count
    ).to eq(1)

    # The test role owns the disposable schema, so the PostgreSQL runtime guard
    # intentionally bypasses transition-context creation. Persist the exact row
    # that the non-owner runtime path creates before exercising reconciliation.
    persist_cash_transition_evidence(
      order:,
      attempt_id:,
      brand_audit_event_id: financial_audit.id,
      idempotency_key: "cash-confirmation-request-001"
    )

    post "/api/v1/branches/#{branch.id}/mobile-command-reconciliations",
      params: { data: { commands: [ {
        intent_id: "intent-cash-payment-committed",
        operation: "payment.cash.confirm",
        target: { kind: "order", order_id: order.id },
        idempotency_key: "cash-confirmation-request-001"
      } ] } },
      headers: mutation_headers(cookie, csrf),
      as: :json

    expect(response).to have_http_status(:ok), response.body
    expect(response.parsed_body.dig("data", 0)).to include(
      "id" => "intent-cash-payment-committed",
      "attributes" => include(
        "outcome" => "committed",
        "resource" => include("type" => "payment_attempt", "id" => attempt_id)
      )
    )
    expect(Payments::Infrastructure::Persistence::PaymentAttemptRecord.where(
      payment_id: payment_for(order).id,
      idempotency_key: "cash-confirmation-request-001"
    ).count).to eq(1)

    post "/api/v1/branches/#{branch.id}/mobile-command-reconciliations",
      params: { data: { commands: [ {
        intent_id: "intent-cash-payment-unobserved",
        operation: "payment.cash.confirm",
        target: { kind: "order", order_id: order.id },
        idempotency_key: "cash-confirmation-not-observed"
      } ] } },
      headers: mutation_headers(cookie, csrf),
      as: :json
    expect(response).to have_http_status(:ok), response.body
    expect(response.parsed_body.dig("data", 0, "attributes")).to include(
      "outcome" => "unknown"
    )
  end

  it "rejects caller-controlled financial fields and conceals an Order in another Branch" do
    order = create_confirmed_order
    cookie, csrf = sign_in_owner
    grant_workforce_capability("pos.payments.cash.confirm")
    headers = mutation_headers(cookie, csrf).merge(
      "Idempotency-Key" => "cash-client-authority-rejected"
    )

    post cash_confirmation_path(order),
      params: { data: { amount: "1", currency: "USD", actor_id: SecureRandom.uuid } },
      headers: headers,
      as: :json

    expect(response).to have_http_status(:unprocessable_content)
    expect(response.parsed_body.dig("error", "code")).to eq("invalid_request")
    expect(payment_for(order)).to have_attributes(funding_status: "unpaid", successful_amount: 0)

    other_branch = create(:branch_record, brand: brand)
    other_order = create_confirmed_order(branch_record: other_branch)
    post cash_confirmation_path(other_order), params: {}, headers: headers, as: :json

    expect(response).to have_http_status(:not_found)
    expect(response.parsed_body.dig("error", "code")).to eq("resource_not_found")
    expect(payment_for(other_order)).to have_attributes(funding_status: "unpaid", successful_amount: 0)
  end

  it "records a customer claim as non-settling review evidence" do
    order = create_confirmed_order
    cookie, csrf = sign_in_owner
    grant_workforce_capability("pos.payments.evidence.submit")
    headers = mutation_headers(cookie, csrf).merge(
      "Idempotency-Key" => "customer-payment-claim-001"
    )

    post evidence_path(order, "customer-claims"),
      params: {
        data: {
          amount: 120_000,
          currency_code: "VND",
          external_reference: "customer-spoken-reference",
          evidence_digest: Digest::SHA256.hexdigest("customer claim note"),
          observed_at: now.iso8601(6)
        }
      },
      headers: headers,
      as: :json

    expect(response).to have_http_status(:created), response.body
    expect(response.parsed_body.dig("data", "attributes")).to include(
      "status" => "open",
      "classification" => "claim_only",
      "evidence" => include("source_type" => "customer_claim")
    )
    expect(payment_for(order)).to have_attributes(funding_status: "unpaid", successful_amount: 0)
    expect(Preparation::Infrastructure::Persistence::DispatchRecord.where(order_id: order.id)).to be_empty
    expect(
      Platform::AuditEvidence::Infrastructure::Persistence::BrandEventRecord.where(
        brand_id: brand.id,
        producer_key: "payments.reconciliation",
        event_type: "payments.reconciliation.evidence_recorded"
      ).count
    ).to eq(1)

    case_id = response.parsed_body.dig("data", "id")
    start_separate_brand_operational_browser
    reviewer_cookie, reviewer_csrf = sign_in_reviewer
    grant_reviewer_capability("pos.payments.reconciliation.approve")
    approval_headers = reconciliation_headers(
      user: reviewer, cookie: reviewer_cookie, csrf: reviewer_csrf, order: order,
      case_id: case_id, decision: "approve", idempotency_key: "customer-claim-approval-denied"
    )
    post reconciliation_approval_path(order, case_id),
      params: {}, headers: approval_headers, as: :json

    expect(response).to have_http_status(:conflict)
    expect(response.parsed_body.dig("error", "code")).to eq("unverified_payment_evidence")
    expect(payment_for(order)).to have_attributes(funding_status: "unpaid", successful_amount: 0)
  end

  it "classifies bank-origin evidence server-side and safely replays the evidence request" do
    order = create_confirmed_order
    cookie, csrf = sign_in_owner
    grant_workforce_capability("pos.payments.bank.observe")
    payload = {
      data: {
        amount: 120_000,
        currency_code: "VND",
        external_reference: "bank-feed-reference-001",
        evidence_digest: Digest::SHA256.hexdigest("bank-origin observation"),
        observed_at: now.iso8601(6)
      }
    }
    observation_headers = lambda do
      payment_action_headers(
        user: owner,
        cookie: cookie,
        csrf: csrf,
        action_code: "pos.payments.bank.observe",
        resource_type: "order_payment",
        resource_reference: order.id,
        decision: "observe",
        attributes: payload.fetch(:data).transform_keys(&:to_s),
        idempotency_key: "bank-observation-exact-001"
      )
    end

    post evidence_path(order, "bank-observations"),
      params: payload, headers: observation_headers.call, as: :json

    expect(response).to have_http_status(:created), response.body
    expect(response.parsed_body.dig("data", "attributes")).to include(
      "status" => "open",
      "classification" => "exact",
      "evidence" => include("source_type" => "bank_observation")
    )
    case_id = response.parsed_body.dig("data", "id")

    post evidence_path(order, "bank-observations"),
      params: payload, headers: observation_headers.call, as: :json

    expect(response).to have_http_status(:ok), response.body
    expect(response.headers.fetch("Idempotent-Replayed")).to eq("true")
    expect(response.parsed_body.dig("data", "id")).to eq(case_id)
    expect(
      Payments::Infrastructure::Persistence::ReconciliationEvidenceRecord.where(
        payment_id: payment_for(order).id
      ).count
    ).to eq(1)
    expect(payment_for(order)).to have_attributes(funding_status: "unpaid", successful_amount: 0)
    expect(Preparation::Infrastructure::Persistence::DispatchRecord.where(order_id: order.id)).to be_empty

    grant_workforce_capability("pos.payments.reconciliation.approve")
    post reconciliation_approval_path(order, case_id),
      params: {},
      headers: reconciliation_headers(
        user: owner, cookie: cookie, csrf: csrf, order: order, case_id: case_id,
        decision: "approve", idempotency_key: "bank-same-actor-approval-denied"
      ),
      as: :json
    expect(response).to have_http_status(:conflict)
    expect(response.parsed_body.dig("error", "code"))
      .to eq("reconciliation_reviewer_separation_required")

    reviewer_cookie, reviewer_csrf = sign_in_reviewer
    grant_reviewer_capability("pos.payments.reconciliation.approve")
    post reconciliation_approval_path(order, case_id),
      params: {},
      headers: reconciliation_headers(
        user: reviewer, cookie: reviewer_cookie, csrf: reviewer_csrf, order: order,
        case_id: case_id, decision: "approve", idempotency_key: "bank-reconciliation-approval-001"
      ),
      as: :json

    expect(response).to have_http_status(:created), response.body
    expect(response.parsed_body.dig("data", "attributes")).to include(
      "status" => "approved",
      "settlement" => include(
        "method" => "bank_transfer",
        "status" => "succeeded",
        "preparation_status" => "pending"
      )
    )
    expect(payment_for(order)).to have_attributes(funding_status: "fully_paid", successful_amount: 120_000)
    expect(Preparation::Infrastructure::Persistence::DispatchRecord.where(order_id: order.id).count).to eq(1)
    expect(
      Platform::AuditEvidence::Infrastructure::Persistence::BrandEventRecord.where(
        brand_id: brand.id,
        producer_key: "payments.pos_operations",
        event_type: "payments.bank_settlement.confirmed"
      ).count
    ).to eq(1)

    post reconciliation_approval_path(order, case_id),
      params: {},
      headers: reconciliation_headers(
        user: reviewer, cookie: reviewer_cookie, csrf: reviewer_csrf, order: order,
        case_id: case_id, decision: "approve", idempotency_key: "bank-reconciliation-approval-001"
      ),
      as: :json

    expect(response).to have_http_status(:ok), response.body
    expect(response.headers.fetch("Idempotent-Replayed")).to eq("true")
    expect(Preparation::Infrastructure::Persistence::DispatchRecord.where(order_id: order.id).count).to eq(1)

    cookie, csrf = sign_in_owner
    grant_workforce_capability("pos.payments.reconciliation.approve")
    post reconciliation_decision_path(order, case_id, "rejections"),
      params: { data: { reason_code: "operator_review_completed" } },
      headers: reconciliation_headers(
        user: owner, cookie: cookie, csrf: csrf, order: order, case_id: case_id,
        decision: "rejected", reason_code: "operator_review_completed",
        idempotency_key: "stale-reconciliation-rejection-001"
      ),
      as: :json
    expect(response).to have_http_status(:conflict)
    expect(response.parsed_body.dig("error", "code")).to eq("reconciliation_transition_invalid")
    expect(payment_for(order)).to have_attributes(funding_status: "fully_paid", successful_amount: 120_000)

    grant_workforce_capability("pos.payments.refund.request")
    post refund_collection_path(order),
      params: { data: { amount: 20_000 } },
      headers: mutation_headers(cookie, csrf).merge(
        "Idempotency-Key" => "bank-refund-request-001"
      ),
      as: :json
    expect(response).to have_http_status(:created), response.body
    refund_id = response.parsed_body.dig("data", "id")
    expect(response.parsed_body.dig("data", "attributes", "method"))
      .to eq("bank_transfer_manual")

    reviewer_cookie, reviewer_csrf = sign_in_reviewer
    grant_reviewer_capability("pos.payments.refund.approve")
    post refund_action_path(order, refund_id, "approvals"),
      params: {},
      headers: refund_approval_headers(
        user: reviewer, cookie: reviewer_cookie, csrf: reviewer_csrf, order: order,
        refund_id: refund_id, idempotency_key: "bank-refund-approval-001"
      ),
      as: :json
    cookie, csrf = sign_in_owner
    grant_workforce_capability("pos.payments.refund.execute")
    post refund_action_path(order, refund_id, "executions"),
      params: {
        data: {
          evidence_digest: Digest::SHA256.hexdigest("outgoing bank refund evidence"),
          external_reference: "bank-refund-transfer-reference"
        }
      },
      headers: refund_execution_headers(
        user: owner, cookie: cookie, csrf: csrf, order: order, refund_id: refund_id,
        data: {
          evidence_digest: Digest::SHA256.hexdigest("outgoing bank refund evidence"),
          external_reference: "bank-refund-transfer-reference"
        },
        idempotency_key: "bank-refund-execution-001"
      ),
      as: :json

    expect(response).to have_http_status(:created), response.body
    expect(payment_for(order)).to have_attributes(
      funding_status: "partially_refunded",
      refunded_amount: 20_000
    )
    execution = Payments::Infrastructure::Persistence::RefundExecutionAttemptRecord.find_by!(
      payment_refund_id: refund_id,
      outcome: "succeeded"
    )
    expect(execution.external_reference_digest)
      .to eq(Digest::SHA256.hexdigest("bank-refund-transfer-reference"))
    expect(execution.attributes.values).not_to include("bank-refund-transfer-reference")
    expect(Preparation::Infrastructure::Persistence::DispatchRecord.where(order_id: order.id).count)
      .to eq(1)
  end

  it "serializes concurrent exact bank approvals into one settlement and one dispatch" do
    order = create_confirmed_order(key_suffix: "concurrent-bank-approval")
    observer_cookie, observer_csrf = sign_in_owner
    grant_workforce_capability("pos.payments.bank.observe")
    submit_bank_observation(
      order,
      amount: 120_000,
      external_reference: "concurrent-bank-reference",
      idempotency_key: "concurrent-bank-observation",
      cookie: observer_cookie,
      csrf: observer_csrf
    )
    expect(response).to have_http_status(:created), response.body
    case_id = response.parsed_body.dig("data", "id")

    reviewer_cookie, reviewer_csrf = sign_in_reviewer
    grant_reviewer_capability("pos.payments.reconciliation.approve")
    headers = 2.times.map do
      reconciliation_headers(
        user: reviewer,
        cookie: reviewer_cookie,
        csrf: reviewer_csrf,
        order:,
        case_id:,
        decision: "approve",
        idempotency_key: "concurrent-bank-approval"
      )
    end
    ready = Queue.new
    start = Queue.new
    workers = headers.map do |request_headers|
      Thread.new do
        integration = ActionDispatch::Integration::Session.new(Rails.application)
        ready << true
        start.pop
        integration.post(
          reconciliation_approval_path(order, case_id),
          params: {},
          headers: request_headers,
          as: :json
        )
        [ integration.response.status, integration.response.parsed_body ]
      ensure
        ActiveRecord::Base.connection_pool.release_connection
      end
    end
    workers.length.times { ready.pop }
    workers.length.times { start << true }
    results = workers.map(&:value)

    expect(results.map(&:first).sort).to eq([ 200, 201 ])
    expect(payment_for(order).reload).to have_attributes(
      funding_status: "fully_paid",
      successful_amount: 120_000
    )
    expect(
      Payments::Infrastructure::Persistence::ReconciliationDecisionRecord.where(
        payment_reconciliation_case_id: case_id,
        decision: "approved"
      ).count
    ).to eq(1)
    expect(
      Payments::Infrastructure::Persistence::PaymentAttemptRecord.where(
        payment_id: payment_for(order).id,
        status: "succeeded"
      ).count
    ).to eq(1)
    expect(Preparation::Infrastructure::Persistence::DispatchRecord.where(order_id: order.id).count)
      .to eq(1)
  ensure
    workers&.each { |worker| worker.join(5) }
  end

  it "records immutable rejection and reopening decisions without settling the Payment" do
    order = create_confirmed_order
    cookie, csrf = sign_in_owner
    grant_workforce_capability("pos.payments.evidence.submit")
    evidence_headers = mutation_headers(cookie, csrf).merge(
      "Idempotency-Key" => "customer-claim-for-resolution-001"
    )
    post evidence_path(order, "customer-claims"),
      params: {
        data: {
          amount: 120_000,
          currency_code: "VND",
          external_reference: "customer-resolution-claim",
          evidence_digest: Digest::SHA256.hexdigest("customer resolution claim"),
          observed_at: now.iso8601(6)
        }
      },
      headers: evidence_headers,
      as: :json
    case_id = response.parsed_body.dig("data", "id")

    grant_workforce_capability("pos.payments.reconciliation.approve")
    post reconciliation_decision_path(order, case_id, "rejections"),
      params: { data: { reason_code: "evidence_unverified" } },
      headers: reconciliation_headers(
        user: owner, cookie: cookie, csrf: csrf, order: order, case_id: case_id,
        decision: "rejected", reason_code: "evidence_unverified",
        idempotency_key: "reconciliation-rejection-001"
      ),
      as: :json

    expect(response).to have_http_status(:created), response.body
    expect(response.parsed_body.dig("data", "attributes", "status")).to eq("rejected")
    expect(payment_for(order)).to have_attributes(funding_status: "unpaid", successful_amount: 0)
    expect(Preparation::Infrastructure::Persistence::DispatchRecord.where(order_id: order.id)).to be_empty

    post reconciliation_decision_path(order, case_id, "rejections"),
      params: { data: { reason_code: "evidence_unverified" } },
      headers: reconciliation_headers(
        user: owner, cookie: cookie, csrf: csrf, order: order, case_id: case_id,
        decision: "rejected", reason_code: "evidence_unverified",
        idempotency_key: "reconciliation-rejection-001"
      ),
      as: :json
    expect(response).to have_http_status(:ok), response.body
    expect(response.headers.fetch("Idempotent-Replayed")).to eq("true")

    post reconciliation_decision_path(order, case_id, "reopenings"),
      params: { data: { reason_code: "review_correction" } },
      headers: reconciliation_headers(
        user: owner, cookie: cookie, csrf: csrf, order: order, case_id: case_id,
        decision: "reopened", reason_code: "review_correction",
        idempotency_key: "reconciliation-reopening-001"
      ),
      as: :json

    expect(response).to have_http_status(:created), response.body
    expect(response.parsed_body.dig("data", "attributes", "status")).to eq("open")
    expect(
      Payments::Infrastructure::Persistence::ReconciliationDecisionRecord.where(
        payment_reconciliation_case_id: case_id
      ).order(:decision_sequence).pluck(:decision)
    ).to eq(%w[rejected reopened])
    expect(
      Platform::AuditEvidence::Infrastructure::Persistence::BrandEventRecord.where(
        brand_id: brand.id,
        producer_key: "payments.reconciliation",
        event_type: %w[payments.reconciliation.rejected payments.reconciliation.reopened]
      ).count
    ).to eq(2)
  end

  it "keeps delayed, discrepant, duplicate and conflicting bank evidence fail-closed" do
    delayed_order = create_confirmed_order(key_suffix: "delayed")
    underpaid_order = create_confirmed_order(key_suffix: "underpaid")
    overpaid_order = create_confirmed_order(key_suffix: "overpaid")
    duplicate_order = create_confirmed_order(key_suffix: "duplicate")
    cookie, csrf = sign_in_owner
    grant_workforce_capability("pos.payments.bank.observe")

    submit_bank_observation(
      delayed_order,
      amount: 120_000,
      external_reference: "delayed-bank-reference",
      idempotency_key: "delayed-bank-observation-001",
      observed_at: now - 2.hours,
      cookie: cookie,
      csrf: csrf
    )
    delayed_case_id = response.parsed_body.dig("data", "id")
    expect(response).to have_http_status(:created), response.body
    expect(response.parsed_body.dig("data", "attributes", "classification")).to eq("exact")

    reviewer_cookie, reviewer_csrf = sign_in_reviewer
    grant_reviewer_capability("pos.payments.reconciliation.approve")
    post reconciliation_approval_path(delayed_order, delayed_case_id),
      params: {},
      headers: reconciliation_headers(
        user: reviewer, cookie: reviewer_cookie, csrf: reviewer_csrf, order: delayed_order,
        case_id: delayed_case_id, decision: "approve",
        idempotency_key: "delayed-bank-approval-001"
      ),
      as: :json
    expect(response).to have_http_status(:created), response.body
    expect(payment_for(delayed_order).funding_status).to eq("fully_paid")
    expect(Preparation::Infrastructure::Persistence::DispatchRecord.where(
      order_id: delayed_order.id
    ).count).to eq(1)

    cookie, csrf = sign_in_owner
    grant_workforce_capability("pos.payments.bank.observe")
    submit_bank_observation(
      underpaid_order,
      amount: 100_000,
      external_reference: "underpayment-bank-reference",
      idempotency_key: "underpayment-observation-001",
      cookie: cookie,
      csrf: csrf
    )
    expect(response.parsed_body.dig("data", "attributes", "classification"))
      .to eq("underpayment")

    submit_bank_observation(
      overpaid_order,
      amount: 130_000,
      external_reference: "overpayment-bank-reference",
      idempotency_key: "overpayment-observation-001",
      cookie: cookie,
      csrf: csrf
    )
    expect(response.parsed_body.dig("data", "attributes", "classification"))
      .to eq("overpayment")

    submit_bank_observation(
      duplicate_order,
      amount: 120_000,
      external_reference: "delayed-bank-reference",
      idempotency_key: "duplicate-bank-observation-001",
      cookie: cookie,
      csrf: csrf
    )
    expect(response.parsed_body.dig("data", "attributes", "classification"))
      .to eq("duplicate")

    submit_bank_observation(
      delayed_order,
      amount: 120_000,
      external_reference: "delayed-bank-reference",
      idempotency_key: "conflicting-bank-observation-001",
      cookie: cookie,
      csrf: csrf
    )
    expect(response.parsed_body.dig("data", "attributes", "classification"))
      .to eq("conflict")

    [ underpaid_order, overpaid_order, duplicate_order ].each do |order|
      expect(payment_for(order)).to have_attributes(funding_status: "unpaid", successful_amount: 0)
      expect(Preparation::Infrastructure::Persistence::DispatchRecord.where(order_id: order.id))
        .to be_empty
    end
  end

  it "records a partial cash refund with approval, failed execution, retry and canonical audit" do
    order = create_confirmed_order
    cookie, csrf = sign_in_owner
    grant_workforce_capability("pos.payments.cash.confirm")
    post cash_confirmation_path(order),
      params: {},
      headers: mutation_headers(cookie, csrf).merge(
        "Idempotency-Key" => "cash-before-refund-request-001"
      ),
      as: :json
    expect(response).to have_http_status(:created), response.body
    dispatch_id = Preparation::Infrastructure::Persistence::DispatchRecord.find_by!(
      order_id: order.id
    ).id

    grant_workforce_capability("pos.payments.refund.request")
    post refund_collection_path(order),
      params: { data: { amount: 20_000 } },
      headers: mutation_headers(cookie, csrf).merge(
        "Idempotency-Key" => "partial-refund-request-001"
      ),
      as: :json

    expect(response).to have_http_status(:created), response.body
    refund_id = response.parsed_body.dig("data", "id")
    expect(response.parsed_body.dig("data", "attributes")).to include(
      "status" => "requested",
      "method" => "cash_manual",
      "amount" => { "amount" => "20000", "currency" => "VND" }
    )

    reviewer_cookie, reviewer_csrf = sign_in_reviewer
    grant_reviewer_capability("pos.payments.refund.approve")
    post refund_action_path(order, refund_id, "approvals"),
      params: {},
      headers: refund_approval_headers(
        user: reviewer, cookie: reviewer_cookie, csrf: reviewer_csrf, order: order,
        refund_id: refund_id, idempotency_key: "partial-refund-approval-001"
      ),
      as: :json
    expect(response).to have_http_status(:created), response.body
    expect(response.parsed_body.dig("data", "attributes", "status")).to eq("approved")

    grant_reviewer_capability("pos.payments.refund.execute")
    post refund_action_path(order, refund_id, "executions"),
      params: { data: {} },
      headers: refund_execution_headers(
        user: reviewer, cookie: reviewer_cookie, csrf: reviewer_csrf, order: order,
        refund_id: refund_id, data: {}, idempotency_key: "partial-refund-same-actor-denied"
      ),
      as: :json
    expect(response).to have_http_status(:conflict)
    expect(response.parsed_body.dig("error", "code"))
      .to eq("refund_executor_separation_required")

    cookie, csrf = sign_in_owner
    grant_workforce_capability("pos.payments.refund.execute")
    post refund_action_path(order, refund_id, "executions"),
      params: { data: {} },
      headers: refund_execution_headers(
        user: owner, cookie: cookie, csrf: csrf, order: order, refund_id: refund_id,
        data: {}, idempotency_key: "partial-refund-intent-001"
      ),
      as: :json
    expect(response).to have_http_status(:created), response.body
    expect(response.parsed_body.dig("data", "attributes", "status")).to eq("execution_pending")
    expect(payment_for(order)).to have_attributes(funding_status: "fully_paid", refunded_amount: 0)

    post refund_action_path(order, refund_id, "executions"),
      params: { data: {} },
      headers: refund_execution_headers(
        user: owner, cookie: cookie, csrf: csrf, order: order, refund_id: refund_id,
        data: {}, idempotency_key: "partial-refund-second-intent-001"
      ),
      as: :json
    expect(response).to have_http_status(:conflict), response.body
    expect(response.parsed_body.dig("error", "code")).to eq("refund_transition_invalid")
    expect(
      Payments::Infrastructure::Persistence::RefundExecutionAttemptRecord.where(
        payment_refund_id: refund_id
      ).count
    ).to eq(1)

    post refund_action_path(order, refund_id, "execution-failures"),
      params: { data: { reason_code: "manual_payout_interrupted" } },
      headers: refund_execution_headers(
        user: owner, cookie: cookie, csrf: csrf, order: order, refund_id: refund_id,
        data: { reason_code: "manual_payout_interrupted" },
        idempotency_key: "partial-refund-failure-001", failure: true
      ),
      as: :json
    expect(response).to have_http_status(:created), response.body
    expect(response.parsed_body.dig("data", "attributes", "status")).to eq("failed")
    expect(payment_for(order)).to have_attributes(funding_status: "fully_paid", refunded_amount: 0)

    post "/api/v1/branches/#{branch.id}/mobile-command-reconciliations",
      params: { data: { commands: [ {
        intent_id: "intent-refund-failure-committed",
        operation: "payment.refund.fail",
        target: { kind: "payment_refund", order_id: order.id, refund_id: refund_id },
        idempotency_key: "partial-refund-failure-001"
      } ] } },
      headers: mutation_headers(cookie, csrf),
      as: :json
    expect(response).to have_http_status(:ok), response.body
    expect(response.parsed_body.dig("data", 0, "attributes")).to include(
      "outcome" => "failed",
      "resource" => include("type" => "payment_refund", "id" => refund_id)
    )

    execution_data = { evidence_digest: Digest::SHA256.hexdigest("cash refund receipt") }
    post refund_action_path(order, refund_id, "executions"),
      params: { data: execution_data },
      headers: refund_execution_headers(
        user: owner, cookie: cookie, csrf: csrf, order: order, refund_id: refund_id,
        data: execution_data, idempotency_key: "partial-refund-execution-001"
      ),
      as: :json

    expect(response).to have_http_status(:created), response.body
    expect(response.parsed_body.dig("data", "attributes", "status")).to eq("succeeded")
    expect(payment_for(order)).to have_attributes(
      funding_status: "partially_refunded",
      successful_amount: 120_000,
      refunded_amount: 20_000
    )
    expect(Preparation::Infrastructure::Persistence::DispatchRecord.find(dispatch_id).status)
      .to eq("pending")

    post refund_action_path(order, refund_id, "executions"),
      params: { data: execution_data },
      headers: refund_execution_headers(
        user: owner, cookie: cookie, csrf: csrf, order: order, refund_id: refund_id,
        data: execution_data, idempotency_key: "partial-refund-execution-001"
      ),
      as: :json
    expect(response).to have_http_status(:ok), response.body
    expect(response.headers.fetch("Idempotent-Replayed")).to eq("true")
    expect(payment_for(order).refunded_amount).to eq(20_000)
    expect(
      Platform::AuditEvidence::Infrastructure::Persistence::BrandEventRecord.where(
        brand_id: brand.id,
        producer_key: "payments.refunds"
      ).pluck(:event_type)
    ).to contain_exactly(
      "payments.refund.requested",
      "payments.refund.approved",
      "payments.refund.execution_pending",
      "payments.refund.execution_failed",
      "payments.refund.execution_succeeded"
    )
  end

  it "serializes concurrent Refund approval and execution into one payout fact" do
    order = create_confirmed_order(key_suffix: "concurrent-refund")
    owner_cookie, owner_csrf = sign_in_owner
    grant_workforce_capability("pos.payments.cash.confirm")
    post cash_confirmation_path(order),
      params: {},
      headers: mutation_headers(owner_cookie, owner_csrf).merge(
        "Idempotency-Key" => "concurrent-refund-settlement"
      ),
      as: :json
    expect(response).to have_http_status(:created), response.body

    grant_workforce_capability("pos.payments.refund.request")
    post refund_collection_path(order),
      params: { data: { amount: 20_000 } },
      headers: mutation_headers(owner_cookie, owner_csrf).merge(
        "Idempotency-Key" => "concurrent-refund-request"
      ),
      as: :json
    expect(response).to have_http_status(:created), response.body
    refund_id = response.parsed_body.dig("data", "id")

    start_separate_brand_operational_browser
    reviewer_cookie, reviewer_csrf = sign_in_reviewer
    grant_reviewer_capability("pos.payments.refund.approve")
    approval_headers = 2.times.map do
      refund_approval_headers(
        user: reviewer,
        cookie: reviewer_cookie,
        csrf: reviewer_csrf,
        order:,
        refund_id:,
        idempotency_key: "concurrent-refund-approval"
      )
    end
    approval_results = race_json_posts(
      path: refund_action_path(order, refund_id, "approvals"),
      params: {},
      headers: approval_headers
    )
    expect(approval_results.map(&:first).sort).to eq([ 200, 201 ])
    expect(
      Payments::Infrastructure::Persistence::RefundApprovalRecord.where(
        payment_refund_id: refund_id
      ).count
    ).to eq(1)

    grant_workforce_capability("pos.payments.refund.execute")
    execution_data = { evidence_digest: Digest::SHA256.hexdigest("concurrent cash payout") }
    execution_headers = 2.times.map do
      refund_execution_headers(
        user: owner,
        cookie: owner_cookie,
        csrf: owner_csrf,
        order:,
        refund_id:,
        data: execution_data,
        idempotency_key: "concurrent-refund-execution"
      )
    end
    execution_results = race_json_posts(
      path: refund_action_path(order, refund_id, "executions"),
      params: { data: execution_data },
      headers: execution_headers
    )
    expect(execution_results.map(&:first).sort).to eq([ 200, 201 ])
    expect(payment_for(order).reload).to have_attributes(
      funding_status: "partially_refunded",
      refunded_amount: 20_000
    )
    expect(
      Payments::Infrastructure::Persistence::RefundExecutionAttemptRecord.where(
        payment_refund_id: refund_id,
        outcome: "succeeded"
      ).count
    ).to eq(1)
    execution = Payments::Infrastructure::Persistence::RefundExecutionAttemptRecord.find_by!(
      payment_refund_id: refund_id,
      outcome: "succeeded"
    )
    expect(
      CashManagement::Infrastructure::Persistence::CashMovementRecord.where(
        source_type: "refund_execution",
        source_id: execution.id
      ).count
    ).to eq(1)
  end

  it "supports a full refund and rejects any amount beyond the remaining refundable balance" do
    order = create_confirmed_order
    cookie, csrf = sign_in_owner
    grant_workforce_capability("pos.payments.cash.confirm")
    post cash_confirmation_path(order),
      params: {},
      headers: mutation_headers(cookie, csrf).merge(
        "Idempotency-Key" => "cash-before-full-refund-001"
      ),
      as: :json

    grant_workforce_capability("pos.payments.refund.request")
    post refund_collection_path(order),
      params: { data: { amount: 120_000 } },
      headers: mutation_headers(cookie, csrf).merge(
        "Idempotency-Key" => "full-refund-request-001"
      ),
      as: :json
    refund_id = response.parsed_body.dig("data", "id")
    expect(response).to have_http_status(:created), response.body

    reviewer_cookie, reviewer_csrf = sign_in_reviewer
    grant_reviewer_capability("pos.payments.refund.approve")
    post refund_action_path(order, refund_id, "approvals"),
      params: {},
      headers: refund_approval_headers(
        user: reviewer, cookie: reviewer_cookie, csrf: reviewer_csrf, order: order,
        refund_id: refund_id, idempotency_key: "full-refund-approval-001"
      ),
      as: :json
    cookie, csrf = sign_in_owner
    grant_workforce_capability("pos.payments.refund.execute")
    post refund_action_path(order, refund_id, "executions"),
      params: { data: { evidence_digest: Digest::SHA256.hexdigest("full cash refund") } },
      headers: refund_execution_headers(
        user: owner, cookie: cookie, csrf: csrf, order: order, refund_id: refund_id,
        data: { evidence_digest: Digest::SHA256.hexdigest("full cash refund") },
        idempotency_key: "full-refund-execution-001"
      ),
      as: :json

    expect(response).to have_http_status(:created), response.body
    expect(payment_for(order)).to have_attributes(
      funding_status: "fully_refunded",
      successful_amount: 120_000,
      refunded_amount: 120_000
    )
    expect(Preparation::Infrastructure::Persistence::DispatchRecord.where(order_id: order.id).count)
      .to eq(1)

    grant_workforce_capability("pos.payments.refund.request")
    post refund_collection_path(order),
      params: { data: { amount: 1 } },
      headers: mutation_headers(cookie, csrf).merge(
        "Idempotency-Key" => "over-refund-request-001"
      ),
      as: :json
    expect(response).to have_http_status(:conflict)
    expect(response.parsed_body.dig("error", "code")).to eq("refundable_amount_exceeded")
  end

  it "lists scoped financial activity with opaque keyset pagination and redacted evidence" do
    order = create_confirmed_order
    cookie, csrf = sign_in_owner
    grant_workforce_capability("pos.payments.cash.confirm")
    post cash_confirmation_path(order),
      params: {},
      headers: mutation_headers(cookie, csrf).merge(
        "Idempotency-Key" => "cash-before-activity-read-001"
      ),
      as: :json

    grant_workforce_capability("pos.payments.refund.request")
    post refund_collection_path(order),
      params: { data: { amount: 20_000 } },
      headers: mutation_headers(cookie, csrf).merge(
        "Idempotency-Key" => "activity-refund-request-001"
      ),
      as: :json
    refund_id = response.parsed_body.dig("data", "id")
    reviewer_cookie, reviewer_csrf = sign_in_reviewer
    grant_reviewer_capability("pos.payments.refund.approve")
    post refund_action_path(order, refund_id, "approvals"),
      params: {},
      headers: refund_approval_headers(
        user: reviewer, cookie: reviewer_cookie, csrf: reviewer_csrf, order: order,
        refund_id: refund_id, idempotency_key: "activity-refund-approval-001"
      ),
      as: :json
    cookie, csrf = sign_in_owner
    grant_workforce_capability("pos.payments.refund.execute")
    post refund_action_path(order, refund_id, "executions"),
      params: { data: { evidence_digest: Digest::SHA256.hexdigest("activity cash receipt") } },
      headers: refund_execution_headers(
        user: owner, cookie: cookie, csrf: csrf, order: order, refund_id: refund_id,
        data: { evidence_digest: Digest::SHA256.hexdigest("activity cash receipt") },
        idempotency_key: "activity-refund-execution-001"
      ),
      as: :json

    grant_workforce_capability("pos.payments.review.read")
    get payment_activity_path(order),
      params: { page: { limit: 2 } },
      headers: { "Cookie" => cookie }

    expect(response).to have_http_status(:ok), response.body
    expect(response.parsed_body.fetch("data").pluck("type"))
      .to eq(%w[payment_refund_execution payment_refund_approval])
    first_page_json = response.body
    expect(first_page_json).not_to include(
      "cash-before-activity-read-001",
      "activity-refund-request-001",
      "activity-refund-approval-001",
      "activity-refund-execution-001",
      Digest::SHA256.hexdigest("activity cash receipt")
    )
    cursor = response.parsed_body.dig("meta", "page", "next_cursor")
    expect(cursor).to be_a(String)
    expect(cursor).not_to include(order.id, refund_id)

    get payment_activity_path(order),
      params: { page: { limit: 2, after: cursor } },
      headers: mutation_headers(cookie, csrf)

    expect(response).to have_http_status(:ok), response.body
    expect(response.parsed_body.fetch("data").pluck("type"))
      .to eq(%w[payment_refund_requested payment_attempt])
    expect(response.parsed_body.dig("meta", "page")).to eq(
      "limit" => 2,
      "next_cursor" => nil,
      "has_more" => false
    )

    tampered = cursor.sub(/\A./) { |character| character == "A" ? "B" : "A" }
    get payment_activity_path(order),
      params: { page: { limit: 2, after: tampered } },
      headers: mutation_headers(cookie, csrf)
    expect(response).to have_http_status(:bad_request)
    expect(response.parsed_body.dig("error", "code")).to eq("invalid_cursor")
  end

  it "recovers authoritative reconciliation and refund state without exposing secrets" do
    order = create_confirmed_order
    cookie, csrf = sign_in_owner
    grant_workforce_capability("pos.payments.evidence.submit")
    post evidence_path(order, "customer-claims"),
      params: {
        data: {
          amount: 120_000,
          currency_code: "VND",
          external_reference: "recovery-customer-reference",
          evidence_digest: Digest::SHA256.hexdigest("recovery claim"),
          observed_at: now.iso8601(6)
        }
      },
      headers: mutation_headers(cookie, csrf).merge(
        "Idempotency-Key" => "recovery-customer-claim-001"
      ),
      as: :json
    case_id = response.parsed_body.dig("data", "id")

    grant_workforce_capability("pos.payments.reconciliation.approve")
    post reconciliation_decision_path(order, case_id, "rejections"),
      params: { data: { reason_code: "evidence_unverified" } },
      headers: reconciliation_headers(
        user: owner, cookie: cookie, csrf: csrf, order: order, case_id: case_id,
        decision: "rejected", reason_code: "evidence_unverified",
        idempotency_key: "recovery-case-rejection-001"
      ),
      as: :json
    expect(response).to have_http_status(:created), response.body

    grant_workforce_capability("pos.payments.cash.confirm")
    post cash_confirmation_path(order), params: {},
      headers: mutation_headers(cookie, csrf).merge(
        "Idempotency-Key" => "recovery-cash-confirmation-001"
      ), as: :json
    grant_workforce_capability("pos.payments.refund.request")
    post refund_collection_path(order), params: { data: { amount: 20_000 } },
      headers: mutation_headers(cookie, csrf).merge(
        "Idempotency-Key" => "recovery-refund-request-001"
      ), as: :json
    refund_id = response.parsed_body.dig("data", "id")

    grant_workforce_capability("pos.payments.refund.approve")
    grant_workforce_capability("pos.payments.review.read")
    get payment_recovery_path(order), headers: { "Cookie" => cookie }

    expect(response).to have_http_status(:ok), response.body
    expect(response.parsed_body.dig("data", "type")).to eq("payment_recovery")
    attributes = response.parsed_body.dig("data", "attributes")
    expect(attributes).to include("order_id" => order.id, "complete" => true)
    expect(attributes.fetch("reconciliation_cases")).to contain_exactly(include(
      "id" => case_id,
      "status" => "rejected",
      "classification" => "claim_only",
      "available_actions" => [ "reopen" ],
      "intervention_required" => true
    ))
    expect(attributes.fetch("refunds")).to contain_exactly(include(
      "id" => refund_id,
      "status" => "requested",
      "available_actions" => [ "approve" ],
      "intervention_required" => true
    ))
    expect(response.body).not_to include(
      "recovery-customer-reference",
      Digest::SHA256.hexdigest("recovery claim"),
      "recovery-customer-claim-001",
      "recovery-refund-request-001"
    )

    first_snapshot = response.parsed_body.dig("data", "attributes")
    rebuilt_snapshot = fresh_application_recovery_snapshot(
      cookie: cookie,
      path: payment_recovery_path(order)
    )
    expect(rebuilt_snapshot).to include(
      "order_id" => first_snapshot.fetch("order_id"),
      "reconciliation_cases" => first_snapshot.fetch("reconciliation_cases"),
      "refunds" => first_snapshot.fetch("refunds")
    )
  end

  it "requires fresh review authority and conceals another Branch from payment recovery" do
    order = create_confirmed_order
    cookie, = sign_in_owner

    get payment_recovery_path(order), headers: { "Cookie" => cookie }

    expect(response).to have_http_status(:not_found)
    expect(response.parsed_body.dig("error", "code")).to eq("resource_not_found")

    grant_workforce_capability("pos.payments.review.read")
    other_branch = create(:branch_record, brand: brand)
    other_order = create_confirmed_order(branch_record: other_branch)
    get payment_recovery_path(other_order), headers: { "Cookie" => cookie }

    expect(response).to have_http_status(:not_found)
    expect(response.parsed_body.dig("error", "code")).to eq("resource_not_found")
  end

  it "authorizes the protected payment activity boundary from the Permission Profile" do
    order = create_confirmed_order
    cookie, = sign_in_owner
    grant_workforce_capability("pos.payments.review.read")

    get payment_activity_path(order), headers: { "Cookie" => cookie }

    expect(response).to have_http_status(:ok), response.body
    expect(response.parsed_body.fetch("data")).to eq([])
  end

  private

  def fresh_application_recovery_snapshot(cookie:, path:)
    script = <<~'RUBY'
      require "action_dispatch/testing/integration"
      require "json"
      request = ActionDispatch::Integration::Session.new(Rails.application)
      request.get(
        ENV.fetch("PAYMENT_RECOVERY_PATH"),
        headers: { "Cookie" => ENV.fetch("PAYMENT_RECOVERY_COOKIE") }
      )
      abort("fresh application recovery returned #{request.response.status}") unless
        request.response.status == 200
      puts "PAYMENT_RECOVERY_RESTART=#{JSON.generate(request.response.parsed_body)}"
    RUBY
    stdout, stderr, status = Open3.capture3(
      {
        "RAILS_ENV" => "test",
        "PAYMENT_RECOVERY_COOKIE" => cookie,
        "PAYMENT_RECOVERY_PATH" => path
      },
      RbConfig.ruby,
      Rails.root.join("bin/rails").to_s,
      "runner",
      script
    )
    expect(status).to be_success, stderr
    evidence = stdout.lines.find { |line| line.start_with?("PAYMENT_RECOVERY_RESTART=") }
    expect(evidence).to be_present, stdout
    JSON.parse(evidence.delete_prefix("PAYMENT_RECOVERY_RESTART=")).dig("data", "attributes")
  end

  def create_confirmed_order(branch_record: branch, key_suffix: SecureRandom.hex(8))
    order = create_order_draft_record(
      actor_id: owner.id,
      branch_id: branch_record.id,
      channel: "takeaway",
      total_amount: 120_000,
      currency_code: "VND",
      idempotency_key: "payment-operation-order-create-#{key_suffix}",
      now: now - 2.minutes
    )
    confirm_order_record(
      order_id: order.id,
      actor_id: owner.id,
      idempotency_key: "payment-operation-order-confirm-#{key_suffix}",
      expected_version: order.lock_version,
      now: now - 1.minute
    )
  end

  def sign_in_owner
    sign_in_user(owner)
  end

  def sign_in_reviewer
    sign_in_user(reviewer)
  end

  def sign_in_user(user)
    post "/api/v1/auth/session",
      params: { brand_id: brand.id, username: user.username, password: password },
      headers: { "Origin" => "http://localhost:5173" }
    expect(response).to have_http_status(:created)
    cookie = response.headers.fetch("Set-Cookie").split(";", 2).first
    csrf = response.parsed_body.dig("session", "csrf_token")
    membership = user == owner ? workforce_membership : reviewer_workforce_membership
    select_permission_profile_branch(membership:, csrf_token: csrf, cookie:)
    [ cookie, csrf ]
  end

  def grant_workforce_capability(action_code)
    grant_user_capability(owner, action_code)
  end

  def grant_reviewer_capability(action_code)
    grant_user_capability(reviewer, action_code)
  end

  def grant_user_capability(user, action_code)
    membership = user == owner ? workforce_membership : reviewer_workforce_membership
    grant_permission_profile_capability(
      membership:,
      capability: action_code
    )
  end

  def mutation_headers(cookie, csrf)
    {
      "Cookie" => cookie,
      "Origin" => "http://localhost:5173",
      "X-CSRF-Token" => csrf
    }
  end

  def persist_cash_transition_evidence(
    order:, attempt_id:, brand_audit_event_id:, idempotency_key:
  )
    now = Time.current
    connection = ActiveRecord::Base.connection
    session = Identity::Infrastructure::Persistence::AuthenticationSessionRecord
      .where(user_id: owner.id).order(created_at: :desc).first!
    Payments::Infrastructure::Persistence::PaymentSettlementTransitionContextRecord.create!(
      backend_pid: connection.select_value("SELECT pg_backend_pid()"),
      transaction_id: connection.select_value("SELECT txid_current()"),
      brand_id: brand.id,
      branch_id: branch.id,
      order_id: order.id,
      payment_id: payment_for(order).id,
      payment_attempt_id: attempt_id,
      actor_id: owner.id,
      session_id: session.id,
      correlation_id: SecureRandom.uuid,
      membership_reference: workforce_membership.id,
      assurance_reference: workforce_membership.id,
      capability: "pos.payments.cash.confirm",
      authority_kind: "permission_profile",
      requested_amount: 120_000,
      currency_code: "VND",
      idempotency_key:,
      expected_attempt_status: "succeeded",
      authorized_at: now,
      decided_at: now,
      applied_at: now,
      completed_at: now,
      brand_audit_event_id:,
      payment_method: "cash",
      created_at: now,
      updated_at: now
    )
  end

  def payment_action_headers(cookie:, csrf:, idempotency_key:, **)
    mutation_headers(cookie, csrf).merge("Idempotency-Key" => idempotency_key)
  end

  def reconciliation_headers(
    user:, cookie:, csrf:, order:, case_id:, decision:, idempotency_key:, reason_code: nil
  )
    attributes = { "order_id" => order.id }
    attributes["reason_code"] = reason_code unless reason_code.nil?
    payment_action_headers(
      user: user,
      cookie: cookie,
      csrf: csrf,
      action_code: "pos.payments.reconciliation.approve",
      resource_type: "payment_reconciliation_case",
      resource_reference: case_id,
      decision: decision,
      attributes: attributes,
      idempotency_key: idempotency_key
    )
  end

  def refund_approval_headers(user:, cookie:, csrf:, order:, refund_id:, idempotency_key:)
    payment_action_headers(
      user: user,
      cookie: cookie,
      csrf: csrf,
      action_code: "pos.payments.refund.approve",
      resource_type: "payment_refund",
      resource_reference: refund_id,
      decision: "approve",
      attributes: { "order_id" => order.id },
      idempotency_key: idempotency_key
    )
  end

  def refund_execution_headers(
    user:, cookie:, csrf:, order:, refund_id:, data:, idempotency_key:, failure: false
  )
    intent_attributes = { "order_id" => order.id }
    if failure
      intent_attributes["failure_reason"] = data.fetch(:reason_code)
    else
      data.each { |key, value| intent_attributes[key.to_s] = value }
    end
    payment_action_headers(
      user: user,
      cookie: cookie,
      csrf: csrf,
      action_code: "pos.payments.refund.execute",
      resource_type: "payment_refund",
      resource_reference: refund_id,
      decision: failure ? "record_failure" : "execute",
      attributes: intent_attributes,
      idempotency_key: idempotency_key
    )
  end

  def cash_confirmation_path(order)
    "/api/v1/branches/#{branch.id}/orders/#{order.id}/payment-attempts/cash-confirmations"
  end

  def evidence_path(order, kind)
    "/api/v1/branches/#{branch.id}/orders/#{order.id}/payment-evidence/#{kind}"
  end

  def reconciliation_approval_path(order, case_id)
    "/api/v1/branches/#{branch.id}/orders/#{order.id}/" \
      "payment-reconciliation-cases/#{case_id}/approvals"
  end

  def reconciliation_decision_path(order, case_id, decision)
    "/api/v1/branches/#{branch.id}/orders/#{order.id}/" \
      "payment-reconciliation-cases/#{case_id}/#{decision}"
  end

  def refund_collection_path(order)
    "/api/v1/branches/#{branch.id}/orders/#{order.id}/refunds"
  end

  def refund_action_path(order, refund_id, action)
    "#{refund_collection_path(order)}/#{refund_id}/#{action}"
  end

  def payment_activity_path(order)
    "/api/v1/branches/#{branch.id}/orders/#{order.id}/payment-activity"
  end

  def payment_recovery_path(order)
    "/api/v1/branches/#{branch.id}/orders/#{order.id}/payment-recovery"
  end

  def submit_bank_observation(
    order, amount:, external_reference:, idempotency_key:, cookie:, csrf:,
    observed_at: now
  )
    data = {
      amount: amount,
      currency_code: "VND",
      external_reference: external_reference,
      evidence_digest: Digest::SHA256.hexdigest("evidence:#{idempotency_key}"),
      observed_at: observed_at.iso8601(6)
    }
    post evidence_path(order, "bank-observations"),
      params: { data: data },
      headers: payment_action_headers(
        user: owner,
        cookie: cookie,
        csrf: csrf,
        action_code: "pos.payments.bank.observe",
        resource_type: "order_payment",
        resource_reference: order.id,
        decision: "observe",
        attributes: data.transform_keys(&:to_s),
        idempotency_key: idempotency_key
      ),
      as: :json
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
