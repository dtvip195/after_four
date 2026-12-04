require "rails_helper"
require_relative "../application/support/application_fakes"

RSpec.describe "Order confirmation commercial snapshot isolation", :concurrency do
  self.use_transactional_tests = false

  let(:now) { Time.utc(2026, 12, 4, 10, 0, 0) }

  it "opens the outer confirmation transaction at repeatable-read isolation" do
    unit_of_work = Orders::Infrastructure::Persistence::ActiveRecordUnitOfWork.new(
      isolation: :repeatable_read
    )

    observed = unit_of_work.call do
      ApplicationRecord.connection.select_value("SHOW transaction_isolation")
    end

    expect(observed).to eq("repeatable read")
  end

  it "joins an ambient repeatable-read transaction" do
    unit_of_work = Orders::Infrastructure::Persistence::ActiveRecordUnitOfWork.new(
      isolation: :repeatable_read
    )

    observed = ApplicationRecord.transaction(isolation: :repeatable_read) do
      unit_of_work.call { ApplicationRecord.connection.select_value("SHOW transaction_isolation") }
    end

    expect(observed).to eq("repeatable read")
  end

  it "rejects an ambient read-committed transaction before yielding" do
    unit_of_work = Orders::Infrastructure::Persistence::ActiveRecordUnitOfWork.new(
      isolation: :repeatable_read
    )
    yielded = false

    expect do
      ApplicationRecord.transaction(isolation: :read_committed) do
        unit_of_work.call { yielded = true }
      end
    end.to raise_error(Orders::Application::Ports::UnitOfWork::IncompatibleIsolation)
    expect(yielded).to be(false)
  end

  it "runs the canonical confirmation path in its own repeatable-read transaction" do
    branch, order, quote_gateway = create_itemized_draft

    result = confirm_use_case(quote_gateway).call(**confirmation_input(branch, order, "canonical-confirmation"))

    expect(result.order.status).to eq("confirmed")
    expect(Payments::Infrastructure::Persistence::PaymentRecord.where(order_id: order.id).count).to eq(1)
  ensure
    cleanup(branch)
  end

  it "participates through a nested savepoint when the ambient transaction is repeatable read" do
    branch, order, quote_gateway = create_itemized_draft

    result = ApplicationRecord.transaction(isolation: :repeatable_read) do
      confirm_use_case(quote_gateway).call(**confirmation_input(branch, order, "ambient-repeatable-confirmation"))
    end

    expect(result.order.status).to eq("confirmed")
    expect(Payments::Infrastructure::Persistence::PaymentRecord.where(order_id: order.id).count).to eq(1)
  ensure
    cleanup(branch)
  end

  it "rejects the canonical path in ambient read committed before any business write" do
    branch, order, quote_gateway = create_itemized_draft

    expect do
      ApplicationRecord.transaction(isolation: :read_committed) do
        confirm_use_case(quote_gateway).call(**confirmation_input(branch, order, "ambient-read-committed"))
      end
    end.to raise_error(Orders::Domain::Errors::RuleViolation) { |error|
      expect(error.code).to eq("incompatible_transaction_isolation")
    }

    persisted = OrderingComposition.dependencies.order_repository.lock(order.id.to_s)
    expect(persisted).to have_attributes(status: "draft", lock_version: 1)
    expect(Payments::Infrastructure::Persistence::PaymentRecord.where(order_id: order.id)).to be_empty
  ensure
    cleanup(branch)
  end

  private

  def create_itemized_draft
    branch = ensure_order_branch_record(SecureRandom.uuid)
    draft = OrderingComposition.create_draft_use_case(clock: -> { now }).call(
      authorization: authorization(branch, :draft_create),
      channel: "takeaway",
      currency_code: "VND",
      idempotency_key: "isolation-order-create-#{SecureRandom.uuid}"
    ).order
    quote_gateway = OrderingApplicationSpecSupport::CommercialQuoteGatewayFake.new
    quote = OrderingApplicationSpecSupport.accepted_quote_result(at: now).quote.with(branch_id: branch.id.to_s)
    quote_gateway.result = Orders::Application::Ports::CommercialQuoteGateway::Result.found(quote)
    result = Orders::Application::UseCases::AddItem.new(
      order_repository: OrderingComposition.dependencies.order_repository,
      quote_gateway: quote_gateway,
      receipt_repository: OrderingComposition.dependencies.receipt_repository,
      commercial_transition_boundary: OrderingComposition.dependencies.commercial_transition_boundary,
      audit_log: OrderingComposition.dependencies.audit_log,
      unit_of_work: OrderingComposition.dependencies.unit_of_work,
      id_generator: -> { SecureRandom.uuid },
      clock: -> { now }
    ).call(
      authorization: authorization(branch, :item_add),
      order_id: draft.id.to_s,
      variant_id: quote.variant_id,
      selections: {},
      quantity: 1,
      note: nil,
      idempotency_key: "isolation-order-item-#{SecureRandom.uuid}",
      expected_version: 0
    )
    [ branch, result.order, quote_gateway ]
  end

  def confirm_use_case(quote_gateway)
    dependencies = OrderingComposition.dependencies
    Orders::Application::UseCases::Confirm.new(
      order_repository: dependencies.order_repository,
      quote_gateway: quote_gateway,
      payment_gateway: dependencies.payment_gateway,
      receipt_repository: dependencies.receipt_repository,
      commercial_transition_boundary: dependencies.commercial_transition_boundary,
      audit_log: dependencies.audit_log,
      unit_of_work: OrderingTransactionAdapter.new(isolation: :repeatable_read),
      payment_window: Orders::Domain::ValueObjects::PaymentWindow.new(300),
      clock: -> { now + 1.second }
    )
  end

  def confirmation_input(branch, order, key)
    {
      authorization: authorization(branch, :confirm),
      order_id: order.id.to_s,
      idempotency_key: key,
      expected_version: order.lock_version
    }
  end

  def authorization(branch, operation)
    issue_order_command_authorization(
      operation: operation,
      actor_id: SecureRandom.uuid,
      branch: branch,
      authorized_at: now
    )
  end

  def cleanup(branch)
    return unless branch

    delete_order_organization_audit_events(branch.brand.organization_id)
    delete_audit_events_as_database_owner(AuditEvent.where(branch_id: branch.id))
    truncate_order_aggregates_as_database_owner
    delete_order_reference_fixture(branch.id)
  end
end
