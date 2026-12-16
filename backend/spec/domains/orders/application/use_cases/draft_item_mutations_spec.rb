require "rails_helper"
require_relative "../support/application_fakes"

RSpec.describe "Draft item mutations" do
  let(:now) { Time.utc(2026, 12, 4, 10, 0, 0) }
  let(:repository) { OrderingApplicationSpecSupport::InMemoryOrderRepository.new }
  let(:quotes) { OrderingApplicationSpecSupport::CommercialQuoteGatewayFake.new }
  let(:receipts) { OrderingApplicationSpecSupport::OperationReceiptRepositoryFake.new }
  let(:repricing_acceptances) { OrderingApplicationSpecSupport::RepricingAcceptanceRepositoryFake.new }
  let(:audit_log) { OrderingApplicationSpecSupport::AuditLogFake.new }
  let(:unit_of_work) { OrderingApplicationSpecSupport::UnitOfWorkFake.new }
  let(:order) do
    draft = Orders::Domain::Aggregates::Order.draft(
      id: OrderingApplicationSpecSupport::ORDER_ID,
      branch_id: OrderingApplicationSpecSupport::BRANCH_ID,
      created_by_actor_id: OrderingApplicationSpecSupport::ACTOR_ID,
      order_number: "AF-DRAFT-MUTATE",
      channel: "takeaway",
      total: Orders::Domain::ValueObjects::OrderTotal.new(amount: 0, currency_code: "VND"),
      creation_idempotency_key: "create-draft-mutate",
      creation_request_fingerprint: "a" * 64,
      created_at: now
    )
    terms = terms_from(OrderingApplicationSpecSupport.accepted_quote_result(at: now).quote)
    draft.add_item(
      id: "2e7d54a0-9a21-4bec-978f-032df0eb8bb9",
      terms: terms,
      quantity: 1,
      note: nil,
      expected_version: 0,
      now: now
    )
    draft
  end

  before do
    repository.seed(order)
    quotes.result = OrderingApplicationSpecSupport.accepted_quote_result(at: now + 1)
  end

  it "changes quantity only when authoritative quote evidence is unchanged" do
    result = Orders::Application::UseCases::ChangeItemQuantity.new(
      **dependencies,
      clock: -> { now + 1 }
    ).call(
      authorization: authorization(:item_update),
      order_id: order.id.to_s,
      item_id: order.items.first.id,
      quantity: 3,
      idempotency_key: "quantity-1",
      expected_version: 1
    )

    expect(result.order.total.amount).to eq(120_000)
    expect(audit_log.events.map(&:first)).to eq([ :item_quantity_changed ])
    expect(repricing_acceptances.acceptances.sole).to have_attributes(
      operation_type: "item_update",
      acceptance_sequence: 1,
      before_quantity: 1,
      after_quantity: 3,
      quantity: 3,
      operation_receipt_id: receipts.receipts.sole.id,
      capability: "pos.orders.update",
      producer_key: "orders.pos_operations",
      event_type: "orders.order.item_quantity_changed",
      event_version: 1
    )
    expect(repricing_acceptances.acceptances.sole.audit_event_id).to be_present
    expect(repricing_acceptances.acceptances.sole.before_state_digest).to match(/\A[0-9a-f]{64}\z/)
    expect(repricing_acceptances.acceptances.sole.after_state_digest).to match(/\A[0-9a-f]{64}\z/)
  end

  [ 1.9, 1.0, "2", true, nil, 0, -1, 100 ].each do |invalid_quantity|
    it "rejects invalid update quantity #{invalid_quantity.inspect}" do
      use_case = Orders::Application::UseCases::ChangeItemQuantity.new(
        **dependencies,
        clock: -> { now + 1 }
      )

      expect do
        use_case.call(
          authorization: authorization(:item_update),
          order_id: order.id.to_s,
          item_id: order.items.first.id,
          quantity: invalid_quantity,
          idempotency_key: "invalid-update-quantity-#{invalid_quantity.inspect}",
          expected_version: 1
        )
      end.to raise_error(Orders::Domain::Errors::RuleViolation) { |error|
        expect(%w[invalid_request invalid_quantity]).to include(error.code)
      }
    end
  end

  it "requires explicit reprice acceptance before adopting changed evidence" do
    changed_quote = quotes.result.quote.with(
      unit_price_amount: 50_000,
      price_version_id: "8e7d54a0-9a21-4bec-978f-032df0eb8bb9",
      evidence_fingerprint: "d" * 64
    )
    quotes.result = Orders::Application::Ports::CommercialQuoteGateway::Result.found(changed_quote)

    expect do
      Orders::Application::UseCases::ChangeItemQuantity.new(
        **dependencies,
        clock: -> { now + 1 }
      ).call(
        authorization: authorization(:item_update),
        order_id: order.id.to_s,
        item_id: order.items.first.id,
        quantity: 2,
        idempotency_key: "quantity-stale",
        expected_version: 1
      )
    end.to raise_error(Orders::Domain::Errors::RuleViolation) { |error|
      expect(error.code).to eq("price_version_conflict")
    }

    use_case = Orders::Application::UseCases::RepriceDraft.new(
      **dependencies,
      repricing_acceptance_repository: repricing_acceptances,
      id_generator: -> { SecureRandom.uuid },
      clock: -> { now + 2 }
    )
    input = {
      authorization: authorization(:draft_reprice),
      order_id: order.id.to_s,
      idempotency_key: "reprice-accept-1",
      expected_version: 1
    }
    result = use_case.call(**input)
    replay = use_case.call(**input)

    expect(result.order.items.first.terms.price_version_id).to eq(changed_quote.price_version_id)
    expect(result.order.total.amount).to eq(50_000)
    expect(replay).to have_attributes(replayed: true, changed_item_ids: result.changed_item_ids)
    expect(audit_log.events.map(&:first)).to eq([ :draft_repriced ])
  end

  it "appends reconstructable evidence for each accepted repricing transition without duplicating replay" do
    changed_quote = quotes.result.quote.with(
      unit_price_amount: 50_000,
      price_version_id: "8e7d54a0-9a21-4bec-978f-032df0eb8bb9",
      publication_decision_reference: "9e7d54a0-9a21-4bec-978f-032df0eb8bb9",
      evidence_fingerprint: "d" * 64
    )
    quotes.result = Orders::Application::Ports::CommercialQuoteGateway::Result.found(changed_quote)
    acceptance_repository = Class.new do
      attr_reader :acceptances

      def initialize
        @acceptances = []
      end

      def next_sequence_for(order_item_id:)
        acceptances.count { |acceptance| acceptance.order_item_id == order_item_id } + 1
      end

      def append_all(values)
        acceptances.concat(values)
      end
    end.new
    use_case = Orders::Application::UseCases::RepriceDraft.new(
      **dependencies,
      repricing_acceptance_repository: acceptance_repository,
      id_generator: -> { "ae7d54a0-9a21-4bec-978f-032df0eb8bb9" },
      clock: -> { now + 2 }
    )
    input = {
      authorization: authorization(:draft_reprice),
      order_id: order.id.to_s,
      idempotency_key: "reprice-evidence-1",
      expected_version: 1
    }

    use_case.call(**input)
    use_case.call(**input)

    expect(acceptance_repository.acceptances).to contain_exactly(
      have_attributes(
        order_item_id: order.items.first.id,
        acceptance_sequence: 1,
        before_price_version_id: "6e7d54a0-9a21-4bec-978f-032df0eb8bb9",
        after_price_version_id: changed_quote.price_version_id,
        before_evidence_fingerprint: "c" * 64,
        after_evidence_fingerprint: "d" * 64,
        before_unit_price_amount: 40_000,
        after_unit_price_amount: 50_000,
        before_publication_decision_reference: "7e7d54a0-9a21-4bec-978f-032df0eb8bb9",
        after_publication_decision_reference: changed_quote.publication_decision_reference,
        actor_id: authorization(:draft_reprice).actor_id,
        accepted_at: now + 2
      )
    )
  end

  it "removes an item through an idempotent command and returns the Draft to zero" do
    result = Orders::Application::UseCases::RemoveItem.new(
      order_repository: repository,
      receipt_repository: receipts,
      commercial_transition_boundary: OrderingApplicationSpecSupport::CommercialTransitionBoundaryFake.new,
      audit_log: audit_log,
      unit_of_work: unit_of_work,
      clock: -> { now + 1 }
    ).call(
      authorization: authorization(:item_remove),
      order_id: order.id.to_s,
      item_id: order.items.first.id,
      idempotency_key: "remove-1",
      expected_version: 1
    )

    expect(result.order.items).to be_empty
    expect(result.order.total.amount).to eq(0)
    expect(audit_log.events.map(&:first)).to eq([ :item_removed ])
  end

  private

  def dependencies
    {
      order_repository: repository,
      quote_gateway: quotes,
      receipt_repository: receipts,
      repricing_acceptance_repository: repricing_acceptances,
      commercial_transition_boundary: OrderingApplicationSpecSupport::CommercialTransitionBoundaryFake.new,
      audit_log: audit_log,
      unit_of_work: unit_of_work,
      id_generator: -> { SecureRandom.uuid }
    }
  end

  def authorization(operation)
    Orders::Application::Contracts::CommandAuthorization.__send__(
      :issue,
      operation: operation,
      actor_id: OrderingApplicationSpecSupport::ACTOR_ID,
      brand_id: SecureRandom.uuid,
      branch_id: OrderingApplicationSpecSupport::BRANCH_ID,
      session_id: SecureRandom.uuid,
      correlation_id: SecureRandom.uuid,
      capability: Orders::Application::Contracts::CommandAuthorization::OPERATION_CAPABILITIES.fetch(operation),
      authority_kind: :permission_profile,
      membership_reference: SecureRandom.uuid,
      employee_reference: nil,
      assurance_reference: SecureRandom.uuid,
      authorized_at: now
    )
  end

  def terms_from(quote)
    Orders::Domain::ValueObjects::AcceptedCommercialTerms.new(
      category_id: quote.category_id,
      category_name: quote.category_name,
      product_id: quote.product_id,
      product_name: quote.product_name,
      variant_id: quote.variant_id,
      variant_name: quote.variant_name,
      modifier_snapshot: quote.modifier_snapshot,
      price_version_id: quote.price_version_id,
      publication_decision_reference: quote.publication_decision_reference,
      unit_price_amount: quote.unit_price_amount,
      currency_code: quote.currency_code,
      menu_revision: quote.menu_revision,
      evaluated_at: quote.evaluated_at,
      accepted_at: now,
      evidence_fingerprint: quote.evidence_fingerprint
    )
  end
end
