require "rails_helper"
require_relative "../domains/orders/application/support/application_fakes"

RSpec.describe "Order repricing acceptance evidence" do
  let(:now) { Time.utc(2026, 12, 4, 10, 0, 0) }
  let(:branch) { ensure_order_branch_record(SecureRandom.uuid) }
  let(:dependencies) { OrderingComposition.dependencies }
  let(:quotes) { OrderingApplicationSpecSupport::CommercialQuoteGatewayFake.new }

  it "retains sequenced before/after evidence, rejects mutation, and rolls persistence failures back" do
    order, item_id = create_itemized_draft
    first_quote = changed_quote(
      amount: 50_000,
      price_version_id: "8e7d54a0-9a21-4bec-978f-032df0eb8bb9",
      publication_reference: "9e7d54a0-9a21-4bec-978f-032df0eb8bb9",
      fingerprint: "d" * 64
    )
    first = reprice(order: order, quote: first_quote, key: "repricing-evidence-first")
    replay = reprice(
      order: first.order,
      quote: first_quote,
      key: "repricing-evidence-first",
      expected_version: order.lock_version
    )

    expect(replay).to have_attributes(replayed: true, changed_item_ids: [ item_id ])
    expect(acceptance_records.count).to eq(1)
    expect(acceptance_records.sole).to have_attributes(
      order_item_id: item_id,
      acceptance_sequence: 1,
      before_price_version_id: "6e7d54a0-9a21-4bec-978f-032df0eb8bb9",
      after_price_version_id: first_quote.price_version_id,
      before_evidence_fingerprint: "c" * 64,
      after_evidence_fingerprint: "d" * 64,
      before_unit_price_amount: 40_000,
      after_unit_price_amount: 50_000,
      actor_id: authorization(:draft_reprice).actor_id
    )

    second_quote = changed_quote(
      amount: 60_000,
      price_version_id: "be7d54a0-9a21-4bec-978f-032df0eb8bb9",
      publication_reference: "ce7d54a0-9a21-4bec-978f-032df0eb8bb9",
      fingerprint: "e" * 64
    )
    second = reprice(order: first.order, quote: second_quote, key: "repricing-evidence-second")

    expect(second.order.total.amount).to eq(60_000)
    expect(acceptance_records.order(:acceptance_sequence).pluck(:acceptance_sequence)).to eq([ 1, 2 ])
    expect(acceptance_records.order(:acceptance_sequence).last).to have_attributes(
      before_price_version_id: first_quote.price_version_id,
      after_price_version_id: second_quote.price_version_id,
      before_publication_decision_reference: first_quote.publication_decision_reference,
      after_publication_decision_reference: second_quote.publication_decision_reference
    )

    record = acceptance_records.first
    expect do
      record.class.transaction(requires_new: true) { record.update_columns(quantity: 2) }
    end.to raise_error(ActiveRecord::StatementInvalid, /order_repricing_acceptance_immutable/)
    expect do
      record.class.transaction(requires_new: true) { record.delete }
    end.to raise_error(ActiveRecord::StatementInvalid, /order_repricing_acceptance_immutable/)
    forged_attributes = record.attributes.except("created_at", "updated_at").merge(
      "id" => SecureRandom.uuid,
      "order_item_id" => SecureRandom.uuid,
      "acceptance_sequence" => 1
    )
    expect do
      record.class.transaction(requires_new: true) do
        record.class.insert_all!([ forged_attributes ])
      end
    end.to raise_error(
      ActiveRecord::StatementInvalid,
      /order_repricing_acceptances_/
    )

    failing_repository = Class.new do
      def initialize(delegate)
        @delegate = delegate
      end

      def next_sequence_for(**arguments)
        @delegate.next_sequence_for(**arguments)
      end

      def append_all(values)
        @delegate.append_all(values)
        raise "injected repricing evidence persistence failure"
      end
    end.new(dependencies.repricing_acceptance_repository)
    failed_quote = changed_quote(
      amount: 70_000,
      price_version_id: "de7d54a0-9a21-4bec-978f-032df0eb8bb9",
      publication_reference: "ee7d54a0-9a21-4bec-978f-032df0eb8bb9",
      fingerprint: "f" * 64
    )

    expect do
      reprice(
        order: second.order,
        quote: failed_quote,
        key: "repricing-evidence-failure",
        repository: failing_repository
      )
    end.to raise_error("injected repricing evidence persistence failure")

    persisted = dependencies.order_repository.lock(order.id.to_s)
    expect(persisted.total.amount).to eq(60_000)
    expect(persisted.items.sole.terms.evidence_fingerprint).to eq("e" * 64)
    expect(acceptance_records.count).to eq(2)
    expect(Orders::Infrastructure::Persistence::OrderOperationReceiptRecord.where(
      order_id: order.id.to_s,
      idempotency_key: "repricing-evidence-failure"
    )).to be_empty
  end

  it "does not record acceptance when exact Published Price evidence is unavailable" do
    order, = create_itemized_draft
    quotes.result = Orders::Application::Ports::CommercialQuoteGateway::Result.unavailable("catalog-unavailable")

    expect do
      build_reprice.call(
        authorization: authorization(:draft_reprice),
        order_id: order.id.to_s,
        idempotency_key: "repricing-missing-price-evidence",
        expected_version: order.lock_version
      )
    end.to raise_error(Orders::Domain::Errors::RuleViolation) { |error|
      expect(error.code).to eq("service_unavailable")
    }
    expect(acceptance_records).to be_empty
  end

  it "records one atomic acceptance for every affected item" do
    order, first_item_id = create_itemized_draft
    original_quote = quotes.result.quote
    second = add_item(
      order: order,
      quote: original_quote,
      quantity: 2,
      key: "repricing-second-item",
      note: "Món thứ hai"
    )
    changed = changed_quote(
      amount: 55_000,
      price_version_id: "fe7d54a0-9a21-4bec-978f-032df0eb8bb9",
      publication_reference: "0f7d54a0-9a21-4bec-978f-032df0eb8bb9",
      fingerprint: "9" * 64
    )

    result = reprice(order: second.order, quote: changed, key: "repricing-multiple-items")

    expect(result.changed_item_ids).to contain_exactly(first_item_id, second.item_id)
    records = acceptance_records.where(idempotency_key: "repricing-multiple-items")
    expect(records.count).to eq(2)
    expect(records.pluck(:order_item_id)).to contain_exactly(first_item_id, second.item_id)
    expect(records.order(:quantity).pluck(:quantity)).to eq([ 1, 2 ])
    expect(records.pluck(:correlation_id).uniq).to contain_exactly(authorization(:draft_reprice).correlation_id)
    expect(Orders::Infrastructure::Persistence::OrderOperationReceiptRecord.where(
      order_id: order.id,
      operation_type: "draft_reprice",
      idempotency_key: "repricing-multiple-items"
    ).count).to eq(1)
  end

  it "rejects invalid publication-decision evidence without recording acceptance" do
    order, = create_itemized_draft
    invalid_quote = quotes.result.quote.with(publication_decision_reference: nil)
    quotes.result = Orders::Application::Ports::CommercialQuoteGateway::Result.found(invalid_quote)

    expect do
      build_reprice.call(
        authorization: authorization(:draft_reprice),
        order_id: order.id.to_s,
        idempotency_key: "repricing-invalid-publication-evidence",
        expected_version: order.lock_version
      )
    end.to raise_error(Orders::Domain::Errors::RuleViolation) { |error|
      expect(error.code).to eq("product_unavailable")
    }
    expect(acceptance_records).to be_empty
  end

  private

  def create_itemized_draft
    draft = OrderingComposition.create_draft_use_case(clock: -> { now }).call(
      authorization: authorization(:draft_create),
      channel: "takeaway",
      currency_code: "VND",
      idempotency_key: "repricing-draft-#{SecureRandom.uuid}"
    ).order
    quote = OrderingApplicationSpecSupport.accepted_quote_result(at: now).quote.with(branch_id: branch.id.to_s)
    quotes.result = Orders::Application::Ports::CommercialQuoteGateway::Result.found(quote)
    result = Orders::Application::UseCases::AddItem.new(
      order_repository: dependencies.order_repository,
      quote_gateway: quotes,
      receipt_repository: dependencies.receipt_repository,
      commercial_transition_boundary: dependencies.commercial_transition_boundary,
      audit_log: dependencies.audit_log,
      unit_of_work: dependencies.unit_of_work,
      id_generator: -> { SecureRandom.uuid },
      clock: -> { now }
    ).call(
      authorization: authorization(:item_add),
      order_id: draft.id.to_s,
      variant_id: quote.variant_id,
      selections: {},
      quantity: 1,
      note: nil,
      idempotency_key: "repricing-item-#{SecureRandom.uuid}",
      expected_version: 0
    )
    [ result.order, result.item_id ]
  end

  def add_item(order:, quote:, quantity:, key:, note: nil)
    quotes.result = Orders::Application::Ports::CommercialQuoteGateway::Result.found(quote)
    Orders::Application::UseCases::AddItem.new(
      order_repository: dependencies.order_repository,
      quote_gateway: quotes,
      receipt_repository: dependencies.receipt_repository,
      commercial_transition_boundary: dependencies.commercial_transition_boundary,
      audit_log: dependencies.audit_log,
      unit_of_work: dependencies.unit_of_work,
      id_generator: -> { SecureRandom.uuid },
      clock: -> { now }
    ).call(
      authorization: authorization(:item_add),
      order_id: order.id.to_s,
      variant_id: quote.variant_id,
      selections: {},
      quantity: quantity,
      note: note,
      idempotency_key: key,
      expected_version: order.lock_version
    )
  end

  def reprice(order:, quote:, key:, expected_version: order.lock_version, repository: dependencies.repricing_acceptance_repository)
    quotes.result = Orders::Application::Ports::CommercialQuoteGateway::Result.found(quote)
    build_reprice(repository: repository).call(
      authorization: authorization(:draft_reprice),
      order_id: order.id.to_s,
      idempotency_key: key,
      expected_version: expected_version
    )
  end

  def build_reprice(repository: dependencies.repricing_acceptance_repository)
    Orders::Application::UseCases::RepriceDraft.new(
      order_repository: dependencies.order_repository,
      quote_gateway: quotes,
      receipt_repository: dependencies.receipt_repository,
      repricing_acceptance_repository: repository,
      commercial_transition_boundary: dependencies.commercial_transition_boundary,
      audit_log: dependencies.audit_log,
      unit_of_work: dependencies.unit_of_work,
      id_generator: -> { SecureRandom.uuid },
      clock: -> { now + 1.minute }
    )
  end

  def changed_quote(amount:, price_version_id:, publication_reference:, fingerprint:)
    OrderingApplicationSpecSupport.accepted_quote_result(at: now + 1.minute).quote.with(
      branch_id: branch.id.to_s,
      unit_price_amount: amount,
      price_version_id: price_version_id,
      publication_decision_reference: publication_reference,
      evidence_fingerprint: fingerprint
    )
  end

  def authorization(operation)
    @authorizations ||= {}
    @authorizations[operation] ||= issue_order_command_authorization(
      operation: operation,
      actor_id: OrderingApplicationSpecSupport::ACTOR_ID,
      branch: branch,
      authorized_at: now
    )
  end

  def acceptance_records
    Orders::Infrastructure::Persistence::OrderRepricingAcceptanceRecord.all
  end
end
