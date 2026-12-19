require "rails_helper"
require_relative "../domains/orders/application/support/application_fakes"

RSpec.describe "Order operational recovery API", type: :request do
  self.use_transactional_tests = false

  let(:brand) { create(:brand_record) }
  let(:branch) { create(:branch_record, brand: brand) }
  let(:password) { "correct horse battery staple" }
  let(:manager) do
    create(
      :identity_user_record,
      brand_id: brand.id,
      username: "operational-recovery-manager",
      password: password,
      password_confirmation: password
    )
  end
  let(:now) { Time.now.utc.change(usec: 0) }
  let!(:workforce_membership) do
    create_permission_profile_membership(user: manager, branch:)
  end

  after do
    connection = ActiveRecord::Base.connection
    truncate_guards.each { |table, trigger| connection.execute("ALTER TABLE public.#{table} DISABLE TRIGGER #{trigger}") }
    connection.execute("TRUNCATE TABLE public.audit_events, public.outbox_events, public.brands CASCADE")
  ensure
    truncate_guards.reverse_each do |table, trigger|
      connection&.execute("ALTER TABLE public.#{table} ENABLE TRIGGER #{trigger}")
    end
  end

  it "executes and reloads an unpaid pre-preparation cancellation without a Refund" do
    order = create_order(total: 50_000, confirmed: false)
    cookie, csrf = sign_in_manager
    grant_workforce_capability("pos.orders.cancel")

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

    grant_workforce_capability("pos.orders.exceptions.read")
    get cancellation_path(order), headers: { "Cookie" => cookie }
    expect(response).to have_http_status(:ok), response.body
    expect(response.parsed_body.dig("data", "cancellation_case", "id")).to eq(case_id)
    expect(response.parsed_body.dig("data", "eligibility")).to eq(
      "cancellable" => false,
      "blocker" => "order_not_cancellable"
    )

    expect do
      order.update!(order_number: "MUTATION-REJECTED")
    end.to raise_error(ActiveRecord::StatementInvalid, /Operationally cancelled Order is immutable/)

    grant_workforce_capability("pos.orders.exceptions.close")
    post "#{cancellation_collection_path(order)}/#{case_id}/closures",
      params: {},
      headers: mutation_headers(cookie, csrf).merge(
        "Idempotency-Key" => "unpaid-case-close-0001"
      ),
      as: :json
    expect(response).to have_http_status(:created), response.body
    expect(response.parsed_body.dig("data", "attributes", "status")).to eq("closed")
  end

  it "fails closed when a paid cancellation races dispatch intake" do
    order = create_supported_order_for_dispatch_race
    cookie, csrf = sign_in_manager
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
    grant_workforce_capability("pos.orders.cancel")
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
    expect(cancellation_status).to eq(409), cancellation_body.inspect
    expect(cancellation_body.dig("error", "code")).to eq("refund_required")
    expect(intake_result).to be_a(Preparation::Application::UseCases::AcceptDispatch::Result)
    expect(order.reload.status).to eq("confirmed")
    expect(
      Orders::Infrastructure::Persistence::OrderCancellationCaseRecord.where(order_id: order.id)
    ).to be_empty
    expect(
      Preparation::Infrastructure::Persistence::CancellationFenceRecord.where(order_id: order.id)
    ).to be_empty
  ensure
    intake_worker&.join(5)
    cancellation_worker&.join(5)
  end

  it "lists Preparation Remakes through the Branch-scoped query" do
    foreign_brand = create(:brand_record)
    foreign_branch = create(:branch_record, brand: foreign_brand)
    peer_branch = create(:branch_record, brand: brand)
    order = create_order(total: 50_000, confirmed: false)
    cookie, csrf = sign_in_manager
    grant_workforce_capability("pos.orders.cancel")
    post cancellation_collection_path(order),
      params: { data: { reason: "Customer changed the order before preparation" } },
      headers: mutation_headers(cookie, csrf).merge("Idempotency-Key" => "remake-scope-cancel-0001"),
      as: :json
    expect(response).to have_http_status(:created), response.body
    case_id = response.parsed_body.dig("data", "id")

    grant_workforce_capability("pos.preparation.remakes.read")
    get remakes_path(order, case_id), headers: { "Cookie" => cookie }, as: :json

    expect(response).to have_http_status(:ok), response.body
    expect(response.parsed_body.fetch("data")).to be_an(Array)
    expect(response.parsed_body.to_json).not_to include(foreign_brand.id)
    expect(response.parsed_body.to_json).not_to include(foreign_branch.id)
    expect(response.parsed_body.to_json).not_to include(peer_branch.id)

    get "/api/v1/branches/#{foreign_branch.id}/orders/#{order.id}/cancellations/#{case_id}/remakes",
      headers: { "Cookie" => cookie }, as: :json
    expect(response).to have_http_status(:not_found), response.body
  end

  it "serializes a cash settlement racing cancellation without contradictory state" do
    order = create_supported_order_for_dispatch_race
    cookie, csrf = sign_in_manager
    open_cash_session
    grant_workforce_capability("pos.payments.cash.confirm")
    grant_workforce_capability("pos.orders.cancel")
    ready = Queue.new
    start = Queue.new

    payment_worker = Thread.new do
      integration = ActionDispatch::Integration::Session.new(Rails.application)
      ready << true
      start.pop
      integration.post(
        "/api/v1/branches/#{branch.id}/orders/#{order.id}/payment-attempts/cash-confirmations",
        params: {},
        headers: mutation_headers(cookie, csrf).merge(
          "Idempotency-Key" => "payment-cancellation-race-payment"
        ),
        as: :json
      )
      [ integration.response.status, integration.response.parsed_body ]
    ensure
      ActiveRecord::Base.connection_pool.release_connection
    end
    cancellation_worker = Thread.new do
      integration = ActionDispatch::Integration::Session.new(Rails.application)
      ready << true
      start.pop
      integration.post(
        cancellation_collection_path(order),
        params: { data: { reason: "Customer cancelled during payment" } },
        headers: mutation_headers(cookie, csrf).merge(
          "Idempotency-Key" => "payment-cancellation-race-cancel"
        ),
        as: :json
      )
      [ integration.response.status, integration.response.parsed_body ]
    ensure
      ActiveRecord::Base.connection_pool.release_connection
    end
    2.times { ready.pop }
    2.times { start << true }

    payment_status, payment_body = payment_worker.value
    cancellation_status, cancellation_body = cancellation_worker.value
    expect([ payment_status, cancellation_status ].sort).to eq([ 201, 409 ]),
      "payment=#{payment_body.inspect} cancellation=#{cancellation_body.inspect}"

    if cancellation_status == 201
      expect(order.reload.status).to eq("cancelled")
      expect(payment_for(order).reload.funding_status).to eq("unpaid")
      expect(
        Orders::Infrastructure::Persistence::OrderCancellationCaseRecord.where(
          order_id: order.id,
          status: "executed"
        )
      ).to exist
    else
      expect(order.reload.status).to eq("confirmed")
      expect(payment_for(order).reload.funding_status).to eq("fully_paid")
      expect(
        Orders::Infrastructure::Persistence::OrderCancellationCaseRecord.where(order_id: order.id)
      ).to be_empty
    end
  ensure
    payment_worker&.join(5)
    cancellation_worker&.join(5)
  end

  it "rejects direct cancellation after payment and preparation have started" do
    order = create_order(total: 80_000, confirmed: true)
    cookie, csrf = sign_in_manager
    payment = make_paid(order, cookie, csrf)
    ticket, item = create_started_preparation(order, payment)
    grant_workforce_capability("pos.orders.cancel")

    post cancellation_collection_path(order),
      params: { data: { reason: "Customer cancellation after preparation started" } },
      headers: mutation_headers(cookie, csrf).merge("Idempotency-Key" => "paid-started-cancel-0001"),
      as: :json
    expect(response).to have_http_status(:conflict), response.body
    expect(response.parsed_body.dig("error", "code")).to eq("refund_required")
    expect(response.parsed_body.dig("error", "message"))
      .to eq("Không thể hủy trực tiếp vì đơn có khoản thanh toán cần hoàn tiền hoặc đối soát.")
    expect(order.reload.status).to eq("confirmed")
    expect(ticket.reload.status).to eq("in_progress")
    expect(item.reload.status).to eq("in_progress")
    expect(
      Orders::Infrastructure::Persistence::OrderCancellationCaseRecord.where(order_id: order.id)
    ).to be_empty
    expect(
      Preparation::Infrastructure::Persistence::CancellationFenceRecord.where(order_id: order.id)
    ).to be_empty
    expect(payment.reload.funding_status).to eq("fully_paid")
  end

  private

  def create_supported_order_for_dispatch_race
    draft = create_order_draft_record(
      actor_id: manager.id,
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
      actor_id: manager.id,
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
      actor_id: manager.id,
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
      actor_id: manager.id,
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
      actor_id: manager.id,
      idempotency_key: "operational-confirm-#{SecureRandom.uuid}",
      expected_version: order.lock_version,
      now: now - 4.minutes
    )
  end

  def make_paid(order, cookie, csrf)
    open_cash_session
    grant_workforce_capability("pos.payments.cash.confirm")
    post "/api/v1/branches/#{branch.id}/orders/#{order.id}/payment-attempts/cash-confirmations",
      params: {},
      headers: mutation_headers(cookie, csrf).merge(
        "Idempotency-Key" => "operational-paid-attempt"
      ),
      as: :json
    expect(response).to have_http_status(:created), response.body
    payment_for(order).reload
  end

  def open_cash_session
    drawer = CashManagement::Infrastructure::Persistence::CashDrawerRecord.create!(
      id: SecureRandom.uuid,
      brand_id: brand.id,
      branch_id: branch.id,
      code: "SHARED",
      currency_code: "VND",
      status: "active"
    )
    CashManagement::Infrastructure::Persistence::CashSessionRecord.create!(
      id: SecureRandom.uuid,
      brand_id: brand.id,
      branch_id: branch.id,
      cash_drawer_id: drawer.id,
      operating_day: now.in_time_zone(branch.timezone_name).to_date,
      sequence: 1,
      status: "open",
      custodian_actor_id: manager.id,
      opening_expected_amount: 2_000_000,
      opening_counted_amount: 2_000_000,
      opened_at: now - 10.minutes,
      open_idempotency_key: "operational-recovery-cash-open"
    )
  end

  def create_started_preparation(order, payment)
    item = create_source_item(order)
    dispatch = Preparation::Infrastructure::Persistence::DispatchRecord.find_by!(order_id: order.id)
    ticket = Preparation::Infrastructure::Persistence::PreparationTicketRecord.create!(
      id: SecureRandom.uuid,
      preparation_dispatch_id: dispatch.id,
      order_id: order.id,
      brand_id: brand.id,
      branch_id: branch.id,
      order_created_at: order.created_at,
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
      started_by_actor_id: manager.id,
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
      brand_id: brand.id,
      branch_id: branch.id,
      order_id: order.id,
      payment_id: payment.id,
      amount: order.total_amount,
      currency_code: "VND",
      refund_method: "cash_manual",
      status: "succeeded",
      request_idempotency_key: "operational-refund-request",
      requested_by_actor_id: manager.id,
      requested_at: now,
      approved_at: now,
      succeeded_at: now,
      created_at: now,
      updated_at: now
    )
    payment.update!(funding_status: "fully_refunded", refunded_amount: order.total_amount)
  end

  def sign_in_manager
    post "/api/v1/auth/session",
      params: { brand_id: brand.id, username: manager.username, password: password },
      headers: { "Origin" => "http://localhost:5173" }
    expect(response).to have_http_status(:created)
    cookie = response.headers.fetch("Set-Cookie").split(";", 2).first
    csrf = response.parsed_body.dig("session", "csrf_token")
    select_permission_profile_branch(membership: workforce_membership, csrf_token: csrf, cookie:)
    [ cookie, csrf ]
  end

  def grant_workforce_capability(action_code)
    grant_permission_profile_capability(membership: workforce_membership, capability: action_code)
  end

  def mutation_headers(cookie, csrf)
    { "Cookie" => cookie, "Origin" => "http://localhost:5173", "X-CSRF-Token" => csrf }
  end

  def cancellation_collection_path(order) = "/api/v1/branches/#{branch.id}/orders/#{order.id}/cancellations"
  def cancellation_path(order) = "/api/v1/branches/#{branch.id}/orders/#{order.id}/cancellation"
  def remakes_path(order, case_id) = "#{cancellation_collection_path(order)}/#{case_id}/remakes"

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
