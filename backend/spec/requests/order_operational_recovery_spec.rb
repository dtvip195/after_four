require "rails_helper"
require_relative "../domains/orders/application/support/application_fakes"

RSpec.describe "Order operational recovery API", type: :request do
  self.use_transactional_tests = false

  let(:organization) { create(:organization_record) }
  let(:brand) { create(:brand_record, organization: organization) }
  let(:branch) { create(:branch_record, brand: brand) }
  let(:approver) { create(:identity_user_record, organization_id: organization.id) }
  let(:password) { "correct horse battery staple" }
  let(:owner) do
    create(
      :identity_user_record,
      organization_id: organization.id,
      username: "operational-recovery-owner",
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
    connection.execute("TRUNCATE TABLE public.audit_events, public.outbox_events, public.organizations CASCADE")
  ensure
    truncate_guards.reverse_each do |table, trigger|
      connection&.execute("ALTER TABLE public.#{table} ENABLE TRIGGER #{trigger}")
    end
  end

  it "executes and reloads an unpaid pre-preparation cancellation without a Refund" do
    order = create_order(total: 50_000, confirmed: false)
    cookie, csrf = sign_in_owner
    grant_owner_mfa("pos.orders.cancel")

    post cancellation_collection_path(order),
      params: { data: { reason: "Customer changed the order before preparation" } },
      headers: mutation_headers(cookie, csrf).merge("Idempotency-Key" => "unpaid-cancel-request-0001"),
      as: :json

    expect(response).to have_http_status(:created), response.body
    case_id = response.parsed_body.dig("data", "id")
    expect(response.parsed_body.dig("data", "attributes")).to include(
      "status" => "executed",
      "payment_state_snapshot" => "unpaid",
      "preparation_state_snapshot" => "none",
      "refund_required" => { "amount" => "0", "currency" => "VND" }
    )
    expect(order.reload.status).to eq("cancelled")

    grant_owner_mfa("pos.orders.exceptions.read")
    get cancellation_path(order), headers: { "Cookie" => cookie }
    expect(response).to have_http_status(:ok), response.body
    expect(response.parsed_body.dig("data", "id")).to eq(case_id)

    expect do
      order.update!(order_number: "MUTATION-REJECTED")
    end.to raise_error(ActiveRecord::StatementInvalid, /Operationally cancelled Order is immutable/)

    grant_owner_mfa("pos.orders.exceptions.close")
    post "#{cancellation_collection_path(order)}/#{case_id}/closures",
      params: {},
      headers: sensitive_headers(
        cookie, csrf, "pos.orders.exceptions.close",
        action_intent(
          resource_type: "order_cancellation_case", resource_reference: case_id,
          decision: "close", attributes: { "order_id" => order.id }
        ),
        "unpaid-case-close-0001"
      ),
      as: :json
    expect(response).to have_http_status(:created), response.body
    expect(response.parsed_body.dig("data", "attributes", "status")).to eq("closed")
  end

  it "fences Preparation when cancellation races dispatch intake" do
    order = create_supported_order_for_dispatch_race
    cookie, csrf = sign_in_owner
    make_paid(order, cookie, csrf)
    dispatch = Preparation::Infrastructure::Persistence::DispatchRecord.find_by!(order_id: order.id)
    event = OutboxEvent.find_by!(
      aggregate_id: dispatch.id,
      event_type: "preparation.dispatch_requested"
    )
    intake_at = Time.current + 1.minute
    work = PreparationComposition.schedule_dispatch_intake_use_case(clock: -> { intake_at })
      .call(limit: 100)
      .find { |candidate| candidate.outbox_event_id == event.id.to_s }
    raise "Preparation Dispatch was not claimable" unless work
    grant_owner_mfa("pos.orders.cancel")
    ready = Queue.new
    start = Queue.new

    intake_worker = Thread.new do
      ActiveRecord::Base.connection_pool.with_connection do
        ready << true
        start.pop
        PreparationComposition.accept_dispatch(
          outbox_event_id: work.outbox_event_id,
          attempt_id: work.attempt_id,
          lease_token: work.lease_token,
          clock: -> { intake_at }
        )
      rescue Preparation::Application::Errors::DispatchIntakeFailure => error
        error
      end
    end
    cancellation_worker = Thread.new do
      integration = ActionDispatch::Integration::Session.new(Rails.application)
      ready << true
      start.pop
      integration.post(
        cancellation_collection_path(order),
        params: { data: { reason: "Customer cancelled during dispatch handoff" } },
        headers: mutation_headers(cookie, csrf).merge(
          "Idempotency-Key" => "cancellation-dispatch-race-cancel"
        ),
        as: :json
      )
      [ integration.response.status, integration.response.parsed_body ]
    ensure
      ActiveRecord::Base.connection_pool.release_connection
    end
    2.times { ready.pop }
    2.times { start << true }

    intake_result = intake_worker.value
    cancellation_status, cancellation_body = cancellation_worker.value
    expect(cancellation_status).to eq(201), cancellation_body.inspect
    if intake_result.is_a?(Preparation::Application::Errors::DispatchIntakeFailure)
      expect(intake_result.code).to eq("order_snapshot_inconsistent")
    else
      expect(intake_result).to be_a(Preparation::Application::UseCases::AcceptDispatch::Result)
    end
    expect(order.reload.status).to eq("cancelled")
    expect(
      Preparation::Infrastructure::Persistence::CancellationFenceRecord.find_by!(
        order_id: order.id
      )
    ).to have_attributes(branch_id: branch.id)
    expect(
      Preparation::Infrastructure::Persistence::PreparationTicketRecord.where(order_id: order.id).count
    ).to be <= 1
    expect(
      Preparation::Infrastructure::Persistence::ActiveRecordPreparationTicketReadModel.new
        .list(
          branch_reference: Preparation::Application::Contracts::BranchReference.new(branch.id),
          status: nil,
          cursor: nil,
          limit: 100
        )
        .facts
        .none? { |ticket| ticket.order_id == order.id.to_s }
    ).to be(true)
  ensure
    intake_worker&.join(5)
    cancellation_worker&.join(5)
  end

  it "requires Owner approval after preparation starts, fences work, and keeps Refund and remake distinct" do
    order = create_order(total: 80_000, confirmed: true)
    cookie, csrf = sign_in_owner
    payment = make_paid(order, cookie, csrf)
    ticket, item = create_started_preparation(order, payment)
    grant_owner_mfa("pos.orders.cancel")

    post cancellation_collection_path(order),
      params: { data: { reason: "Customer cancellation after preparation started" } },
      headers: mutation_headers(cookie, csrf).merge("Idempotency-Key" => "paid-started-cancel-0001"),
      as: :json
    expect(response).to have_http_status(:created), response.body
    case_id = response.parsed_body.dig("data", "id")
    expect(response.parsed_body.dig("data", "attributes")).to include(
      "status" => "awaiting_owner",
      "payment_state_snapshot" => "paid",
      "preparation_state_snapshot" => "in_progress"
    )

    grant_owner_mfa("pos.orders.cancel.approve")
    post "#{cancellation_collection_path(order)}/#{case_id}/approvals",
      params: {},
      headers: sensitive_headers(
        cookie, csrf, "pos.orders.cancel.approve",
        action_intent(
          resource_type: "order_cancellation_case", resource_reference: case_id,
          decision: "approve", attributes: { "order_id" => order.id }
        ),
        "paid-started-approval-0001"
      ),
      as: :json
    expect(response).to have_http_status(:created), response.body
    expect(response.parsed_body.dig("data", "attributes")).to include(
      "status" => "executed",
      "refund_required" => { "amount" => "80000", "currency" => "VND" }
    )
    expect(order.reload.status).to eq("cancelled")
    expect(Preparation::Infrastructure::Persistence::CancellationFenceRecord.find_by!(order_id: order.id))
      .to have_attributes(order_cancellation_case_id: case_id)
    expect(Preparation::Infrastructure::Persistence::CancellationConsequenceRecord.find_by!(
      order_cancellation_case_id: case_id, preparation_item_id: item.id
    )).to have_attributes(consequence_type: "waste", source_status: "in_progress")

    expect do
      Payments::Infrastructure::Persistence::PaymentAttemptRecord.create!(
        payment_id: payment.id,
        method: "cash",
        status: "succeeded",
        requested_amount: 80_000,
        confirmed_amount: 80_000,
        currency_code: "VND",
        idempotency_key: "post-cancellation-payment-attempt",
        confirmed_by_actor_id: owner.id,
        confirmed_at: now,
        created_at: now,
        updated_at: now
      )
    end.to raise_error(ActiveRecord::StatementInvalid, /Cancelled Order cannot receive a new successful Payment/)

    grant_owner_mfa("pos.preparation.remakes.request")
    post remakes_path(order, case_id),
      params: { data: { original_preparation_item_id: item.id, reason: "Replace affected drink" } },
      headers: mutation_headers(cookie, csrf).merge("Idempotency-Key" => "remake-request-0001"),
      as: :json
    expect(response).to have_http_status(:created), response.body
    remake_id = response.parsed_body.dig("data", "id")

    grant_owner_mfa("pos.preparation.remakes.approve")
    post "#{remakes_path(order, case_id)}/#{remake_id}/approvals",
      params: {},
      headers: sensitive_headers(
        cookie, csrf, "pos.preparation.remakes.approve",
        action_intent(
          resource_type: "preparation_remake", resource_reference: remake_id,
          decision: "approve", attributes: { "order_id" => order.id, "case_id" => case_id }
        ),
        "remake-approve-0001"
      ),
      as: :json
    expect(response).to have_http_status(:created), response.body

    grant_owner_mfa("pos.preparation.remakes.execute")
    post "#{remakes_path(order, case_id)}/#{remake_id}/queues",
      params: {},
      headers: mutation_headers(cookie, csrf).merge("Idempotency-Key" => "remake-queue-0001"),
      as: :json
    expect(response).to have_http_status(:created), response.body
    expect(response.parsed_body.dig("data", "attributes", "status")).to eq("queued")

    grant_owner_mfa("pos.orders.exceptions.close")
    post "#{cancellation_collection_path(order)}/#{case_id}/closures",
      params: {},
      headers: sensitive_headers(
        cookie, csrf, "pos.orders.exceptions.close",
        action_intent(
          resource_type: "order_cancellation_case", resource_reference: case_id,
          decision: "close", attributes: { "order_id" => order.id }
        ),
        "blocked-case-close-0001"
      ),
      as: :json
    expect(response).to have_http_status(:conflict)
    expect(response.parsed_body.dig("error", "details", "blockers"))
      .to include("refund_not_succeeded", "remake_outstanding")

    grant_owner_mfa("pos.preparation.remakes.execute")
    post "#{remakes_path(order, case_id)}/#{remake_id}/completions",
      params: {},
      headers: mutation_headers(cookie, csrf).merge("Idempotency-Key" => "remake-complete-0001"),
      as: :json
    expect(response).to have_http_status(:created), response.body
    record_successful_refund(order, payment)

    post "#{cancellation_collection_path(order)}/#{case_id}/closures",
      params: {},
      headers: sensitive_headers(
        cookie, csrf, "pos.orders.exceptions.close",
        action_intent(
          resource_type: "order_cancellation_case", resource_reference: case_id,
          decision: "close", attributes: { "order_id" => order.id }
        ),
        "paid-case-close-0001"
      ),
      as: :json
    expect(response).to have_http_status(:created), response.body
    expect(response.parsed_body.dig("data", "attributes", "status")).to eq("closed")
    expect(ticket.reload.status).to eq("in_progress")
  end

  private

  def create_supported_order_for_dispatch_race
    draft = create_order_draft_record(
      actor_id: owner.id,
      branch_id: branch.id,
      channel: "takeaway",
      currency_code: "VND",
      idempotency_key: "cancellation-dispatch-race-order",
      now: now - 5.minutes
    )
    quote_gateway = OrderingApplicationSpecSupport::CommercialQuoteGatewayFake.new
    quote = OrderingApplicationSpecSupport.accepted_quote_result(at: now - 4.minutes).quote.with(
      branch_id: branch.id.to_s
    )
    quote_gateway.result = Orders::Application::Ports::CommercialQuoteGateway::Result.found(quote)
    dependencies = OrderingComposition.dependencies
    add_authorization = issue_order_command_authorization(
      operation: :item_add,
      actor_id: owner.id,
      branch: branch,
      authorized_at: now - 4.minutes
    )
    added = Orders::Application::UseCases::AddItem.new(
      order_repository: dependencies.order_repository,
      quote_gateway: quote_gateway,
      receipt_repository: dependencies.receipt_repository,
      commercial_transition_boundary: dependencies.commercial_transition_boundary,
      audit_log: dependencies.audit_log,
      unit_of_work: dependencies.unit_of_work,
      id_generator: -> { SecureRandom.uuid },
      clock: -> { now - 4.minutes }
    ).call(
      authorization: add_authorization,
      order_id: draft.id.to_s,
      variant_id: quote.variant_id,
      selections: {},
      quantity: 2,
      note: nil,
      idempotency_key: "cancellation-dispatch-race-item",
      expected_version: draft.lock_version
    )
    confirm_authorization = issue_order_command_authorization(
      operation: :confirm,
      actor_id: owner.id,
      branch: branch,
      authorized_at: now - 3.minutes
    )
    confirmed = Orders::Application::UseCases::Confirm.new(
      order_repository: dependencies.order_repository,
      quote_gateway: quote_gateway,
      payment_gateway: dependencies.payment_gateway,
      receipt_repository: dependencies.receipt_repository,
      commercial_transition_boundary: dependencies.commercial_transition_boundary,
      audit_log: dependencies.audit_log,
      unit_of_work: dependencies.unit_of_work,
      payment_window: Orders::Domain::ValueObjects::PaymentWindow.new(300),
      clock: -> { now - 3.minutes }
    ).call(
      authorization: confirm_authorization,
      order_id: added.order.id.to_s,
      idempotency_key: "cancellation-dispatch-race-confirm",
      expected_version: added.order.lock_version
    )
    Orders::Infrastructure::Persistence::OrderRecord.find(confirmed.order.id)
  end

  def create_order(total:, confirmed:)
    order = create_order_draft_record(
      actor_id: owner.id,
      branch_id: branch.id,
      channel: "takeaway",
      total_amount: total,
      currency_code: "VND",
      idempotency_key: "operational-order-#{SecureRandom.uuid}",
      now: now - 5.minutes
    )
    return order unless confirmed
    confirm_order_record(
      order_id: order.id,
      actor_id: owner.id,
      idempotency_key: "operational-confirm-#{SecureRandom.uuid}",
      expected_version: order.lock_version,
      now: now - 4.minutes
    )
  end

  def make_paid(order, cookie, csrf)
    drawer = CashManagement::Infrastructure::Persistence::CashDrawerRecord.create!(
      id: SecureRandom.uuid,
      organization_id: organization.id,
      branch_id: branch.id,
      code: "SHARED",
      currency_code: "VND",
      status: "active"
    )
    CashManagement::Infrastructure::Persistence::CashSessionRecord.create!(
      id: SecureRandom.uuid,
      organization_id: organization.id,
      branch_id: branch.id,
      cash_drawer_id: drawer.id,
      operating_day: now.in_time_zone(branch.timezone_name).to_date,
      sequence: 1,
      status: "open",
      custodian_actor_id: owner.id,
      opening_expected_amount: 2_000_000,
      opening_counted_amount: 2_000_000,
      opened_at: now - 10.minutes,
      open_idempotency_key: "operational-recovery-cash-open"
    )
    grant_owner_mfa("pos.payments.cash.confirm")
    post "/api/v1/branches/#{branch.id}/orders/#{order.id}/payment-attempts/cash-confirmations",
      params: {},
      headers: mutation_headers(cookie, csrf).merge(
        "Idempotency-Key" => "operational-paid-attempt"
      ),
      as: :json
    expect(response).to have_http_status(:created), response.body
    payment_for(order).reload
  end

  def create_started_preparation(order, payment)
    item = create_source_item(order)
    dispatch = Preparation::Infrastructure::Persistence::DispatchRecord.find_by!(order_id: order.id)
    ticket = Preparation::Infrastructure::Persistence::PreparationTicketRecord.create!(
      id: SecureRandom.uuid,
      preparation_dispatch_id: dispatch.id,
      order_id: order.id,
      organization_id: organization.id,
      branch_id: branch.id,
      order_number_snapshot: order.order_number,
      service_channel: order.channel,
      source_snapshot_fingerprint: "c" * 64,
      status: "in_progress",
      accepted_at: now - 2.minutes,
      started_at: now - 1.minute,
      created_at: now - 2.minutes,
      updated_at: now - 1.minute
    )
    preparation_item = Preparation::Infrastructure::Persistence::PreparationItemRecord.create!(
      id: SecureRandom.uuid,
      preparation_ticket_id: ticket.id,
      order_id: order.id,
      source_order_item_id: item.id,
      product_id: item.product_id,
      product_name_snapshot: item.product_name_snapshot,
      variant_id: item.variant_id,
      variant_name_snapshot: item.variant_name_snapshot,
      modifier_snapshot: item.modifier_snapshot,
      source_confirmed_at: item.confirmed_at,
      source_price_version_id: item.price_version_id,
      source_publication_decision_reference: item.publication_decision_reference,
      source_quote_evidence_fingerprint: item.quote_evidence_fingerprint,
      quantity: item.quantity,
      note: item.note,
      status: "in_progress",
      started_by_actor_id: owner.id,
      started_at: now - 1.minute,
      created_at: now - 2.minutes,
      updated_at: now - 1.minute
    )
    [ ticket, preparation_item ]
  end

  def create_source_item(order)
    Orders::Infrastructure::Persistence::OrderItemRecord.create!(
      order_id: order.id,
      category_id: SecureRandom.uuid,
      category_name_snapshot: "Coffee",
      product_id: SecureRandom.uuid,
      product_name_snapshot: "Cold Brew",
      variant_id: SecureRandom.uuid,
      variant_name_snapshot: "Regular",
      modifier_snapshot: [],
      price_version_id: SecureRandom.uuid,
      publication_decision_reference: SecureRandom.uuid,
      unit_price_amount: order.total_amount,
      quantity: 1,
      line_total_amount: order.total_amount,
      currency_code: "VND",
      menu_revision: 1,
      quote_evaluated_at: now - 5.minutes,
      quote_accepted_at: now - 5.minutes,
      quote_evidence_fingerprint: "b" * 64,
      confirmed_at: now - 4.minutes,
      created_at: now - 5.minutes,
      updated_at: now - 4.minutes
    )
  end

  def record_successful_refund(order, payment)
    Payments::Infrastructure::Persistence::RefundRecord.create!(
      id: SecureRandom.uuid,
      organization_id: organization.id,
      branch_id: branch.id,
      order_id: order.id,
      payment_id: payment.id,
      amount: order.total_amount,
      currency_code: "VND",
      refund_method: "cash_manual",
      status: "succeeded",
      request_idempotency_key: "operational-refund-request",
      requested_by_actor_id: owner.id,
      requested_at: now,
      approved_at: now,
      succeeded_at: now,
      created_at: now,
      updated_at: now
    )
    payment.update!(funding_status: "fully_refunded", refunded_amount: order.total_amount)
  end

  def sign_in_owner
    post "/api/v1/auth/session",
      params: { organization_id: organization.id, username: owner.username, password: password },
      headers: { "Origin" => "http://localhost:5173" }
    expect(response).to have_http_status(:created)
    [ response.headers.fetch("Set-Cookie").split(";", 2).first, response.parsed_body.dig("session", "csrf_token") ]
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
    { "Cookie" => cookie, "Origin" => "http://localhost:5173", "X-CSRF-Token" => csrf }
  end

  def sensitive_headers(cookie, csrf, action_code, intent, idempotency_key)
    mutation_headers(cookie, csrf).merge(
      grant_action_assurance(
        user: owner,
        branch: branch,
        action_code: action_code,
        intent: intent,
        evaluated_at: now
      ),
      "Idempotency-Key" => idempotency_key
    )
  end

  def cancellation_collection_path(order) = "/api/v1/branches/#{branch.id}/orders/#{order.id}/cancellations"
  def cancellation_path(order) = "/api/v1/branches/#{branch.id}/orders/#{order.id}/cancellation"
  def remakes_path(order, case_id) = "#{cancellation_collection_path(order)}/#{case_id}/remakes"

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
