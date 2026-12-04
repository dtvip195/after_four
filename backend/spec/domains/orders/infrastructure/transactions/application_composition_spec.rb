require "rails_helper"
require_relative "../../application/support/application_fakes"

RSpec.describe "Ordering Application composition" do
  self.use_transactional_tests = false

  after do
    next unless @branch

    delete_order_organization_audit_events(@branch.brand.organization_id)
    delete_audit_events_as_database_owner(AuditEvent.where(branch_id: @branch.id))
    truncate_order_aggregates_as_database_owner
    delete_order_reference_fixture(@branch.id)
  end

  it "persists an empty Draft without a premature Payment through the canonical use case" do
    branch_id = SecureRandom.uuid
    branch = ensure_order_branch_record(branch_id)
    @branch = branch
    now = Time.utc(2026, 11, 14, 10, 0, 0)
    authorization = issue_order_command_authorization(
      operation: :draft_create,
      actor_id: SecureRandom.uuid,
      branch: branch,
      authorized_at: now
    )
    result = OrderingComposition.create_draft_use_case(clock: -> { now }).call(
      authorization: authorization,
      channel: "takeaway",
      currency_code: "VND",
      idempotency_key: "application-composition-create"
    )

    expect(Orders::Infrastructure::Persistence::OrderRecord.find(result.order.id.to_s)).to have_attributes(
      status: "draft",
      total_amount: 0,
      order_number: a_string_matching(/\AAF-[0-9A-F]{12}\z/)
    )
    expect(result.payment_reference).to be_nil
    expect(Payments::Infrastructure::Persistence::PaymentRecord.where(order_id: result.order.id.to_s)).to be_empty
  end

  it "constructs every POS 2D mutation with its required evidence dependencies" do
    expect(OrderingComposition.add_item_use_case).to be_a(Orders::Application::UseCases::AddItem)
    expect(OrderingComposition.change_item_quantity_use_case)
      .to be_a(Orders::Application::UseCases::ChangeItemQuantity)
    expect(OrderingComposition.remove_item_use_case).to be_a(Orders::Application::UseCases::RemoveItem)
    expect(OrderingComposition.reprice_draft_use_case).to be_a(Orders::Application::UseCases::RepriceDraft)
    expect(OrderingComposition.confirm_use_case).to be_a(Orders::Application::UseCases::Confirm)
  end

  it "uses the validated configured payment window exactly" do
    previous_window = Rails.configuration.x.orders.payment_window_seconds
    actor_id = SecureRandom.uuid
    now = Time.utc(2026, 11, 14, 10, 0, 0)
    @branch = ensure_order_branch_record(SecureRandom.uuid)
    order = create_order_draft_record(
      actor_id: actor_id,
      branch_id: @branch.id,
      channel: "takeaway",
      currency_code: "VND",
      idempotency_key: "application-composition-window",
      now: now
    )
    quote_gateway = OrderingApplicationSpecSupport::CommercialQuoteGatewayFake.new
    quote = OrderingApplicationSpecSupport.accepted_quote_result(at: now).quote.with(branch_id: @branch.id.to_s)
    quote_gateway.result = Orders::Application::Ports::CommercialQuoteGateway::Result.found(quote)
    dependencies = OrderingComposition.dependencies
    added = Orders::Application::UseCases::AddItem.new(
      order_repository: dependencies.order_repository,
      quote_gateway: quote_gateway,
      receipt_repository: dependencies.receipt_repository,
      commercial_transition_boundary: dependencies.commercial_transition_boundary,
      audit_log: dependencies.audit_log,
      unit_of_work: dependencies.unit_of_work,
      id_generator: -> { SecureRandom.uuid },
      clock: -> { now }
    ).call(
      authorization: issue_order_command_authorization(
        operation: :item_add,
        actor_id: actor_id,
        branch: @branch,
        authorized_at: now
      ),
      order_id: order.id,
      variant_id: quote.variant_id,
      selections: {},
      quantity: 2,
      note: nil,
      idempotency_key: "application-composition-add",
      expected_version: 0
    )
    allow(OrderingCatalogQuoteAdapter).to receive(:new).and_return(quote_gateway)
    Rails.configuration.x.orders.payment_window_seconds = 900

    result = confirm_order_record(
      order_id: added.order.id,
      actor_id: actor_id,
      idempotency_key: "application-composition-confirm",
      expected_version: added.order.lock_version,
      now: now
    )

    expect(result.payment_expires_at).to eq(now + 15.minutes)
  ensure
    Rails.configuration.x.orders.payment_window_seconds = previous_window
  end
end
