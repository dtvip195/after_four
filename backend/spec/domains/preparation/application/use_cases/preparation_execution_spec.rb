require "rails_helper"

RSpec.describe "Preparation execution commands" do
  let(:now) { Time.utc(2026, 12, 5, 14, 0, 0) }
  let(:ticket) { build_ticket }
  let(:ticket_repository) { TicketRepositoryFake.new(ticket) }
  let(:receipt_repository) { ReceiptRepositoryFake.new }
  let(:audit_log) { AuditLogFake.new }
  let(:unit_of_work) { UnitOfWorkFake.new }
  let(:dependencies) do
    {
      ticket_repository: ticket_repository,
      receipt_repository: receipt_repository,
      audit_log: audit_log,
      unit_of_work: unit_of_work,
      transition_boundary: TransitionBoundaryFake.new,
      clock: -> { now }
    }
  end

  it "starts an Item, records a receipt and canonical audit, then replays the original response snapshot" do
    command = Preparation::Application::UseCases::StartPreparationItem.new(**dependencies)
    authorization = authorization_for(:item_start)

    applied = command.call(
      authorization: authorization,
      ticket_id: ticket.id,
      item_id: ticket.items.first.id,
      idempotency_key: "preparation-start-key-0001",
      expected_version: 0
    )

    expect(applied).not_to be_replayed
    expect(applied.ticket).to have_attributes(status: "in_progress", lock_version: 1)
    expect(applied.ticket.items.first).to have_attributes(status: "in_progress", started_at: now)
    expect(receipt_repository.receipts.one?).to be(true)
    expect(audit_log.calls).to contain_exactly(
      include(
        operation: :item_started,
        authorization: authorization,
        idempotency_key: "preparation-start-key-0001"
      )
    )

    ticket.complete_item(
      item_id: ticket.items.first.id,
      actor_id: authorization.actor_id,
      expected_version: 1,
      now: now + 60
    )
    replayed = command.call(
      authorization: authorization,
      ticket_id: ticket.id,
      item_id: ticket.items.first.id,
      idempotency_key: "preparation-start-key-0001",
      expected_version: 0
    )

    expect(replayed).to be_replayed
    expect(replayed.ticket).to have_attributes(status: "in_progress", lock_version: 1)
    expect(replayed.ticket.items.first).to have_attributes(status: "in_progress", completed_at: nil)
    expect(audit_log.calls.length).to eq(1)
  end

  it "rejects a changed request under the same idempotency key" do
    command = Preparation::Application::UseCases::StartPreparationItem.new(**dependencies)
    authorization = authorization_for(:item_start)
    command.call(
      authorization: authorization,
      ticket_id: ticket.id,
      item_id: ticket.items.first.id,
      idempotency_key: "preparation-conflict-key",
      expected_version: 0
    )

    expect do
      command.call(
        authorization: authorization,
        ticket_id: ticket.id,
        item_id: ticket.items.last.id,
        idempotency_key: "preparation-conflict-key",
        expected_version: 1
      )
    end.to raise_error(Preparation::Domain::Errors::RuleViolation) { |error|
      expect(error.code).to eq("idempotency_conflict")
    }
  end

  it "completes an in-progress Item without completing the Ticket" do
    authorization = authorization_for(:item_complete)
    ticket.start_item(
      item_id: ticket.items.first.id,
      actor_id: authorization.actor_id,
      expected_version: 0,
      now: now - 60
    )
    command = Preparation::Application::UseCases::CompletePreparationItem.new(**dependencies)

    result = command.call(
      authorization: authorization,
      ticket_id: ticket.id,
      item_id: ticket.items.first.id,
      idempotency_key: "preparation-complete-item-key",
      expected_version: 1
    )

    expect(result.ticket).to have_attributes(status: "in_progress", completed_at: nil, lock_version: 2)
    expect(result.ticket.items.first).to have_attributes(status: "completed", completed_at: now)
    expect(audit_log.calls.first.fetch(:operation)).to eq(:item_completed)
  end

  it "explicitly completes a Ticket only after every Item is complete" do
    authorization = authorization_for(:ticket_complete)
    ticket.items.each do |item|
      ticket.start_item(
        item_id: item.id,
        actor_id: authorization.actor_id,
        expected_version: ticket.lock_version,
        now: now - 120
      )
      ticket.complete_item(
        item_id: item.id,
        actor_id: authorization.actor_id,
        expected_version: ticket.lock_version,
        now: now - 60
      )
    end
    command = Preparation::Application::UseCases::CompletePreparationTicket.new(**dependencies)

    result = command.call(
      authorization: authorization,
      ticket_id: ticket.id,
      idempotency_key: "preparation-complete-ticket-key",
      expected_version: ticket.lock_version
    )

    expect(result.ticket).to have_attributes(status: "completed", completed_at: now, lock_version: 5)
    expect(audit_log.calls.first.fetch(:operation)).to eq(:ticket_completed)
  end

  it "rejects untrusted authorization and Branch scope mismatches" do
    command = Preparation::Application::UseCases::StartPreparationItem.new(**dependencies)
    input = {
      ticket_id: ticket.id,
      item_id: ticket.items.first.id,
      idempotency_key: "preparation-forbidden-key",
      expected_version: 0
    }

    expect { command.call(authorization: Object.new, **input) }
      .to raise_error(Preparation::Domain::Errors::RuleViolation) { |error| expect(error.code).to eq("forbidden") }

    wrong_branch = authorization_for(:item_start, branch_id: SecureRandom.uuid)
    expect { command.call(authorization: wrong_branch, **input) }
      .to raise_error(Preparation::Domain::Errors::RuleViolation) do |error|
        expect(error.code).to eq("resource_not_found")
      end
  end

  it "recognizes Inventory consumption once at Item start and not on replay or completion" do
    gateway = InventoryGatewayFake.new
    start = Preparation::Application::UseCases::StartPreparationItem.new(
      **dependencies,
      inventory_consumption_gateway: gateway
    )
    authorization = authorization_for(:item_start)
    input = {
      authorization: authorization,
      ticket_id: ticket.id,
      item_id: ticket.items.first.id,
      idempotency_key: "preparation-inventory-start-0001",
      expected_version: 0
    }

    start.call(**input)
    start.call(**input)

    expect(gateway.calls).to contain_exactly(
      include(
        ticket: ticket,
        item: ticket.items.first,
        actor_id: authorization.actor_id,
        idempotency_key: "preparation-inventory-start-0001",
        recognized_at: now
      )
    )

    complete = Preparation::Application::UseCases::CompletePreparationItem.new(
      **dependencies,
      inventory_consumption_gateway: gateway
    )
    complete.call(
      authorization: authorization_for(:item_complete),
      ticket_id: ticket.id,
      item_id: ticket.items.first.id,
      idempotency_key: "preparation-inventory-complete-0001",
      expected_version: 1
    )
    expect(gateway.calls.length).to eq(1)
  end

  def authorization_for(operation, branch_id: ticket.branch_id)
    Preparation::Application::Contracts::CommandAuthorization.__send__(
      :issue,
      operation: operation,
      actor_id: "d0000000-0000-4000-8000-000000000001",
      brand_id: ticket.brand_id,
      branch_id: branch_id,
      session_id: "d0000000-0000-4000-8000-000000000002",
      correlation_id: "d0000000-0000-4000-8000-000000000003",
      capability: "pos.preparation.work.execute",
      authority_kind: :permission_profile,
      membership_reference: "d0000000-0000-4000-8000-000000000004",
      employee_reference: "d0000000-0000-4000-8000-000000000005",
      assurance_reference: nil,
      authorized_at: now - 300
    )
  end

  def build_ticket
    Preparation::Domain::Aggregates::PreparationTicket.queued(
      id: "10000000-0000-4000-8000-000000000001",
      dispatch_id: "20000000-0000-4000-8000-000000000001",
      order_id: "30000000-0000-4000-8000-000000000001",
      brand_id: "40000000-0000-4000-8000-000000000001",
      branch_id: "50000000-0000-4000-8000-000000000001",
      order_number: "AF-PREP-COMMAND",
      order_created_at: now - 900,
      source_snapshot_fingerprint: "a" * 64,
      items: [ item_attributes(1), item_attributes(2) ],
      accepted_at: now - 600
    )
  end

  def item_attributes(sequence)
    {
      id: format("60000000-0000-4000-8000-%012d", sequence),
      source_order_item_id: format("70000000-0000-4000-8000-%012d", sequence),
      product_id: format("80000000-0000-4000-8000-%012d", sequence),
      product_name: "Product #{sequence}",
      variant_id: format("90000000-0000-4000-8000-%012d", sequence),
      variant_name: "Variant #{sequence}",
      modifier_snapshot: [],
      source_confirmed_at: now - 660,
      source_price_version_id: format("a0000000-0000-4000-8000-%012d", sequence),
      source_publication_decision_reference: format("b0000000-0000-4000-8000-%012d", sequence),
      source_quote_evidence_fingerprint: "b" * 64,
      quantity: 1,
      note: nil,
      created_at: now - 600
    }
  end

  class TicketRepositoryFake
    attr_reader :ticket, :save_count

    def initialize(ticket)
      @ticket = ticket
      @save_count = 0
    end

    def lock(_ticket_id) = ticket

    def save(_ticket)
      @save_count += 1
      ticket
    end
  end

  class ReceiptRepositoryFake
    attr_reader :receipts

    def initialize
      @receipts = []
    end

    def find(ticket_id:, operation_type:, idempotency_key:)
      receipts.find do |receipt|
        receipt.ticket_id == ticket_id && receipt.operation_type == operation_type &&
          receipt.idempotency_key == idempotency_key
      end
    end

    def add(receipt)
      stored = receipt.with(id: SecureRandom.uuid)
      receipts << stored
      stored
    end
  end

  class AuditLogFake
    attr_reader :calls

    def initialize
      @calls = []
    end

    %i[item_started item_completed ticket_completed].each do |operation|
      define_method(operation) do |**attributes|
        calls << attributes.merge(operation: operation)
        Object.new
      end
    end
  end

  class TransitionBoundaryFake
    def open_execution(**) = nil
    def complete_execution(**) = nil
  end

  class InventoryGatewayFake
    attr_reader :calls

    def initialize
      @calls = []
    end

    def consume(**attributes)
      calls << attributes
      { status: "posted" }
    end
  end

  class UnitOfWorkFake
    Transaction = Data.define(:capability, :connection, :transaction)

    def call
      yield Transaction.new(capability: Object.new, connection: Object.new, transaction: Object.new)
    end
  end
end
