require "rails_helper"

RSpec.describe Preparation::Application::UseCases::AcceptDispatch do
  let(:now) { Time.utc(2026, 12, 5, 12, 0, 0) }
  let(:brand_id) { "11111111-1111-4111-8111-111111111111" }
  let(:branch_id) { "22222222-2222-4222-8222-222222222222" }
  let(:order_id) { "33333333-3333-4333-8333-333333333333" }
  let(:dispatch_id) { "44444444-4444-4444-8444-444444444444" }
  let(:event_id) { "55555555-5555-4555-8555-555555555555" }
  let(:invocation_id) { event_id }
  let(:lease_token) { "66666666-6666-4666-8666-666666666666" }
  let(:source_item_id) { "77777777-7777-4777-8777-777777777777" }

  it "creates one Ticket Item, accepts Dispatch, audits, and acknowledges atomically" do
    dispatch = pending_dispatch
    event = dispatch_event
    snapshot = order_snapshot
    ticket_repository = instance_double(
      Preparation::Application::Ports::PreparationTicketRepository,
      find_by_dispatch_id: nil,
      add: nil
    )
    dispatch_repository = instance_double(
      Preparation::Application::Ports::DispatchRepository,
      lock: dispatch,
      save: nil
    )
    outbox = instance_double(
      Preparation::Application::Ports::DispatchOutboxConsumer,
      find: event,
      lock: event,
      acknowledge: nil
    )
    audit = instance_double(Preparation::Application::Ports::TicketAuditLog, ticket_created: nil)
    attempt_repository = instance_double(
      Preparation::Application::Ports::DispatchAttemptRepository,
      active: intake_attempt,
      succeed: intake_attempt,
      fail: intake_attempt
    )
    transaction_context = Struct.new(:connection).new(Object.new)
    unit_of_work = instance_double(Preparation::Application::Ports::UnitOfWork)
    allow(unit_of_work).to receive(:call).and_yield(transaction_context)

    result = described_class.new(
      order_snapshot_source: instance_double(
        Preparation::Application::Ports::OrderSnapshotSource,
        fetch_for_acceptance: Preparation::Application::Ports::OrderSnapshotSource::Result.found(snapshot)
      ),
      dispatch_repository: dispatch_repository,
      ticket_repository: ticket_repository,
      attempt_repository: attempt_repository,
      outbox: outbox,
      audit_log: audit,
      unit_of_work: unit_of_work,
      id_generator: sequence_ids,
      clock: -> { now },
      failure_reference_source: -> { SecureRandom.uuid },
      transition_boundary: transition_boundary
    ).call(outbox_event_id: event_id, attempt_id: intake_attempt.id, lease_token: lease_token)

    expect(result).not_to be_replayed
    expect(result.ticket).to have_attributes(
      id: "88888888-8888-4888-8888-888888888888",
      dispatch_id: dispatch_id,
      brand_id: brand_id,
      branch_id: branch_id,
      status: "queued"
    )
    expect(result.ticket.items).to contain_exactly(
      have_attributes(
        id: "99999999-9999-4999-8999-999999999999",
        source_order_item_id: source_item_id,
        quantity: 2,
        note: "Mang đi"
      )
    )
    expect(dispatch).to have_attributes(status: "dispatched", dispatched_at: now)
    expect(ticket_repository).to have_received(:add).with(result.ticket)
    expect(dispatch_repository).to have_received(:save).with(dispatch)
    expect(audit).to have_received(:ticket_created).with(
      transaction: transaction_context,
      transition_context: nil,
      ticket: result.ticket,
      dispatch: dispatch,
      outbox_event: event,
      system_invocation_id: invocation_id,
      now: now
    )
    expect(outbox).to have_received(:acknowledge).with(event: event, now: now)
    expect(attempt_repository).to have_received(:succeed).with(
      attempt_id: intake_attempt.id,
      lease_token: lease_token
    )
  end

  it "fails closed before mutation for an incompatible Outbox payload" do
    invalid_event = dispatch_event.with(payload: dispatch_event.payload.merge("branch_id" => SecureRandom.uuid))
    outbox = instance_double(
      Preparation::Application::Ports::DispatchOutboxConsumer,
      find: invalid_event,
      lock: invalid_event
    )
    unit_of_work = instance_double(Preparation::Application::Ports::UnitOfWork)
    allow(unit_of_work).to receive(:call).and_yield(Struct.new(:connection).new(Object.new))

    expect do
      build_use_case(outbox:, unit_of_work:).call(
        outbox_event_id: event_id,
        attempt_id: intake_attempt.id,
        lease_token: lease_token
      )
    end.to raise_error(Preparation::Application::Errors::DispatchIntakeFailure) do |error|
      expect(error).to have_attributes(code: "outbox_payload_inconsistent", classification: :evidence_integrity)
    end
  end

  it "records unsupported source evidence as a non-retryable terminal attempt" do
    event = dispatch_event
    outbox = instance_double(
      Preparation::Application::Ports::DispatchOutboxConsumer,
      find: event,
      lock: event
    )
    attempts = instance_double(
      Preparation::Application::Ports::DispatchAttemptRepository,
      active: intake_attempt,
      succeed: intake_attempt,
      fail: intake_attempt
    )
    unit_of_work = instance_double(Preparation::Application::Ports::UnitOfWork)
    allow(unit_of_work).to receive(:call).and_yield(Struct.new(:connection).new(Object.new))
    use_case = described_class.new(
      order_snapshot_source: instance_double(
        Preparation::Application::Ports::OrderSnapshotSource,
        fetch_for_acceptance: Preparation::Application::Ports::OrderSnapshotSource::Result.unsupported
      ),
      dispatch_repository: instance_double(
        Preparation::Application::Ports::DispatchRepository,
        lock: pending_dispatch
      ),
      ticket_repository: instance_double(
        Preparation::Application::Ports::PreparationTicketRepository,
        find_by_dispatch_id: nil
      ),
      attempt_repository: attempts,
      outbox: outbox,
      audit_log: instance_double(Preparation::Application::Ports::TicketAuditLog),
      unit_of_work: unit_of_work,
      id_generator: -> { SecureRandom.uuid },
      clock: -> { now },
      failure_reference_source: -> { "aaaaaaaa-2222-4222-8222-aaaaaaaaaaaa" },
      transition_boundary: transition_boundary
    )

    expect do
      use_case.call(outbox_event_id: event_id, attempt_id: intake_attempt.id, lease_token: lease_token)
    end.to raise_error(Preparation::Application::Errors::DispatchIntakeFailure) do |error|
      expect(error).to have_attributes(code: "order_snapshot_unsupported", classification: :unsupported)
    end
    expect(attempts).to have_received(:fail).with(
      attempt_id: intake_attempt.id,
      lease_token: lease_token,
      classification: :unsupported,
      error_code: "order_snapshot_unsupported",
      failure_reference: "aaaaaaaa-2222-4222-8222-aaaaaaaaaaaa",
      source_snapshot_fingerprint: nil
    )
  end

  it "fails closed with no fingerprint when a found source result contains a malformed snapshot" do
    event = dispatch_event
    attempts = instance_double(
      Preparation::Application::Ports::DispatchAttemptRepository,
      active: intake_attempt,
      succeed: intake_attempt,
      fail: intake_attempt
    )
    unit_of_work = instance_double(Preparation::Application::Ports::UnitOfWork)
    allow(unit_of_work).to receive(:call).and_yield(Struct.new(:connection).new(Object.new))
    use_case = described_class.new(
      order_snapshot_source: instance_double(
        Preparation::Application::Ports::OrderSnapshotSource,
        fetch_for_acceptance:
          Preparation::Application::Ports::OrderSnapshotSource::Result.found(Object.new)
      ),
      dispatch_repository: instance_double(
        Preparation::Application::Ports::DispatchRepository,
        lock: pending_dispatch
      ),
      ticket_repository: instance_double(
        Preparation::Application::Ports::PreparationTicketRepository,
        find_by_dispatch_id: nil
      ),
      attempt_repository: attempts,
      outbox: instance_double(
        Preparation::Application::Ports::DispatchOutboxConsumer,
        find: event,
        lock: event
      ),
      audit_log: instance_double(Preparation::Application::Ports::TicketAuditLog),
      unit_of_work: unit_of_work,
      id_generator: -> { SecureRandom.uuid },
      clock: -> { now },
      failure_reference_source: -> { "aaaaaaaa-4444-4444-8444-aaaaaaaaaaaa" },
      transition_boundary: transition_boundary
    )

    expect do
      use_case.call(outbox_event_id: event_id, attempt_id: intake_attempt.id, lease_token: lease_token)
    end.to raise_error(Preparation::Application::Errors::DispatchIntakeFailure) do |error|
      expect(error).to have_attributes(
        code: "intake_dependency_unavailable",
        classification: :transient
      )
    end
    expect(attempts).to have_received(:fail).with(
      attempt_id: intake_attempt.id,
      lease_token: lease_token,
      classification: :transient,
      error_code: "intake_dependency_unavailable",
      failure_reference: "aaaaaaaa-4444-4444-8444-aaaaaaaaaaaa",
      source_snapshot_fingerprint: nil
    )
  end

  it "replays only an exact existing Ticket snapshot without appending another Audit event" do
    snapshot = order_snapshot
    ticket = persisted_ticket(snapshot: snapshot)
    audit = instance_double(Preparation::Application::Ports::TicketAuditLog, ticket_created: nil)
    attempts = instance_double(
      Preparation::Application::Ports::DispatchAttemptRepository,
      active: intake_attempt,
      succeed: intake_attempt,
      fail: intake_attempt
    )
    event = dispatch_event.with(status: "published")
    outbox = instance_double(
      Preparation::Application::Ports::DispatchOutboxConsumer,
      find: event,
      lock: event,
      acknowledge: nil
    )

    result = replay_use_case(
      ticket: ticket,
      snapshot: snapshot,
      audit: audit,
      attempts: attempts,
      outbox: outbox
    ).call(outbox_event_id: event_id, attempt_id: intake_attempt.id, lease_token: lease_token)

    expect(result).to be_replayed
    expect(result.ticket).to eq(ticket)
    expect(audit).not_to have_received(:ticket_created)
    expect(outbox).not_to have_received(:acknowledge)
    expect(attempts).to have_received(:succeed).with(
      attempt_id: intake_attempt.id,
      lease_token: lease_token
    )
  end

  it "rejects replay when the retained source fingerprint conflicts" do
    snapshot = order_snapshot
    ticket = persisted_ticket(snapshot: snapshot, source_snapshot_fingerprint: "c" * 64)

    expect do
      replay_use_case(ticket: ticket, snapshot: snapshot).call(
        outbox_event_id: event_id,
        attempt_id: intake_attempt.id,
        lease_token: lease_token
      )
    end.to raise_error(Preparation::Application::Errors::DispatchIntakeFailure) do |error|
      expect(error).to have_attributes(
        code: "existing_ticket_inconsistent",
        classification: :evidence_integrity
      )
    end
  end

  it "carries an observed source fingerprint into durable post-bind failure evidence" do
    snapshot = order_snapshot
    ticket = persisted_ticket(snapshot: snapshot, source_snapshot_fingerprint: "c" * 64)
    attempts = instance_double(
      Preparation::Application::Ports::DispatchAttemptRepository,
      active: intake_attempt,
      succeed: intake_attempt,
      fail: intake_attempt
    )

    expect do
      replay_use_case(ticket: ticket, snapshot: snapshot, attempts: attempts).call(
        outbox_event_id: event_id,
        attempt_id: intake_attempt.id,
        lease_token: lease_token
      )
    end.to raise_error(Preparation::Application::Errors::DispatchIntakeFailure)

    expect(attempts).to have_received(:fail).with(
      attempt_id: intake_attempt.id,
      lease_token: lease_token,
      classification: :evidence_integrity,
      error_code: "existing_ticket_inconsistent",
      failure_reference: "aaaaaaaa-3333-4333-8333-aaaaaaaaaaaa",
      source_snapshot_fingerprint: snapshot.source_snapshot_fingerprint
    )
  end

  it "rejects replay when the retained Item set conflicts despite the same fingerprint" do
    snapshot = order_snapshot
    ticket = persisted_ticket(snapshot: snapshot, quantity: snapshot.items.first.quantity + 1)

    expect do
      replay_use_case(ticket: ticket, snapshot: snapshot).call(
        outbox_event_id: event_id,
        attempt_id: intake_attempt.id,
        lease_token: lease_token
      )
    end.to raise_error(Preparation::Application::Errors::DispatchIntakeFailure) do |error|
      expect(error.code).to eq("existing_ticket_inconsistent")
    end
  end

  private

  def build_use_case(outbox:, unit_of_work:)
    described_class.new(
      order_snapshot_source: instance_double(Preparation::Application::Ports::OrderSnapshotSource),
      dispatch_repository: instance_double(
        Preparation::Application::Ports::DispatchRepository,
        lock: pending_dispatch
      ),
      ticket_repository: instance_double(Preparation::Application::Ports::PreparationTicketRepository),
      attempt_repository: instance_double(
        Preparation::Application::Ports::DispatchAttemptRepository,
        active: intake_attempt,
        succeed: intake_attempt,
        fail: intake_attempt
      ),
      outbox: outbox,
      audit_log: instance_double(Preparation::Application::Ports::TicketAuditLog),
      unit_of_work: unit_of_work,
      id_generator: -> { SecureRandom.uuid },
      clock: -> { now },
      failure_reference_source: -> { SecureRandom.uuid },
      transition_boundary: transition_boundary
    )
  end

  def replay_use_case(
    ticket:, snapshot:, audit: instance_double(Preparation::Application::Ports::TicketAuditLog),
    attempts: instance_double(
      Preparation::Application::Ports::DispatchAttemptRepository,
      active: intake_attempt,
      succeed: intake_attempt,
      fail: intake_attempt
    ),
    outbox: nil
  )
    event = dispatch_event.with(status: "published")
    dispatch = pending_dispatch
    dispatch.accept!(now: now - 1.second)
    transaction_context = Struct.new(:connection).new(Object.new)
    unit_of_work = instance_double(Preparation::Application::Ports::UnitOfWork)
    allow(unit_of_work).to receive(:call).and_yield(transaction_context)
    described_class.new(
      order_snapshot_source: instance_double(
        Preparation::Application::Ports::OrderSnapshotSource,
        fetch_for_acceptance: Preparation::Application::Ports::OrderSnapshotSource::Result.found(snapshot)
      ),
      dispatch_repository: instance_double(
        Preparation::Application::Ports::DispatchRepository,
        lock: dispatch
      ),
      ticket_repository: instance_double(
        Preparation::Application::Ports::PreparationTicketRepository,
        find_by_dispatch_id: ticket
      ),
      attempt_repository: attempts,
      outbox: outbox || instance_double(
        Preparation::Application::Ports::DispatchOutboxConsumer,
        find: event,
        lock: event,
        acknowledge: nil
      ),
      audit_log: audit,
      unit_of_work: unit_of_work,
      id_generator: -> { SecureRandom.uuid },
      clock: -> { now },
      failure_reference_source: -> { "aaaaaaaa-3333-4333-8333-aaaaaaaaaaaa" },
      transition_boundary: transition_boundary
    )
  end

  def intake_attempt
    Preparation::Application::Ports::DispatchAttemptRepository::Attempt.new(
      id: "aaaaaaaa-1111-4111-8111-aaaaaaaaaaaa",
      dispatch_id: dispatch_id,
      outbox_event_id: event_id,
      attempt_number: 1,
      attempt_key: invocation_id,
      system_invocation_id: invocation_id,
      status: "started",
      started_at: now,
      completed_at: nil,
      failure_classification: nil,
      error_code: nil,
      failure_reference: nil,
      lease_expires_at: now + 2.minutes,
      heartbeat_at: now
    )
  end

  def transition_boundary
    instance_double(
      Preparation::Application::Ports::TransitionBoundary,
      open_intake: nil,
      bind_intake_snapshot: nil,
      complete_intake: nil
    )
  end

  def pending_dispatch
    Preparation::Domain::Aggregates::Dispatch.pending(
      id: dispatch_id,
      order_id: order_id,
      payment_id: "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa",
      branch_id: branch_id,
      idempotency_key: "settlement:test",
      requested_at: now - 1.minute
    )
  end

  def dispatch_event
    Preparation::Application::Ports::DispatchOutboxConsumer::Event.new(
      id: event_id,
      event_type: "preparation.dispatch_requested",
      aggregate_type: "PreparationDispatch",
      aggregate_id: dispatch_id,
      payload: {
        "order_id" => order_id,
        "payment_id" => "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa",
        "branch_id" => branch_id
      }.freeze,
      status: "pending",
      occurred_at: now - 1.minute
    )
  end

  def order_snapshot
    item = Preparation::Application::Ports::OrderSnapshotSource::Item.new(
      source_order_item_id: source_item_id,
      product_id: "bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb",
      product_name: "Cold Brew",
      variant_id: "cccccccc-cccc-4ccc-8ccc-cccccccccccc",
      variant_name: "Regular",
      modifier_snapshot: [],
      source_confirmed_at: now - 2.minutes,
      source_price_version_id: "dddddddd-dddd-4ddd-8ddd-dddddddddddd",
      source_publication_decision_reference: "eeeeeeee-eeee-4eee-8eee-eeeeeeeeeeee",
      source_quote_evidence_fingerprint: "f" * 64,
      quantity: 2,
      note: "Mang đi"
    )
    Preparation::Application::Ports::OrderSnapshotSource::Snapshot.new(
      order_id: order_id,
      brand_id: brand_id,
      branch_id: branch_id,
      order_number: "AF-PREP-001",
      order_created_at: now - 5.minutes,
      source_snapshot_fingerprint: "d" * 64,
      items: [ item ].freeze
    )
  end

  def persisted_ticket(snapshot:, source_snapshot_fingerprint: snapshot.source_snapshot_fingerprint,
    quantity: snapshot.items.first.quantity)
    source = snapshot.items.first
    Preparation::Domain::Aggregates::PreparationTicket.queued(
      id: "88888888-8888-4888-8888-888888888888",
      dispatch_id: dispatch_id,
      order_id: snapshot.order_id,
      brand_id: snapshot.brand_id,
      branch_id: snapshot.branch_id,
      order_number: snapshot.order_number,
      order_created_at: snapshot.order_created_at,
      source_snapshot_fingerprint: source_snapshot_fingerprint,
      accepted_at: now - 1.minute,
      items: [
        {
          id: "99999999-9999-4999-8999-999999999999",
          source_order_item_id: source.source_order_item_id,
          product_id: source.product_id,
          product_name: source.product_name,
          variant_id: source.variant_id,
          variant_name: source.variant_name,
          modifier_snapshot: source.modifier_snapshot,
          source_confirmed_at: source.source_confirmed_at,
          source_price_version_id: source.source_price_version_id,
          source_publication_decision_reference: source.source_publication_decision_reference,
          source_quote_evidence_fingerprint: source.source_quote_evidence_fingerprint,
          quantity: quantity,
          note: source.note,
          created_at: now - 1.minute
        }
      ]
    )
  end

  def sequence_ids
    ids = %w[
      88888888-8888-4888-8888-888888888888
      99999999-9999-4999-8999-999999999999
    ]
    -> { ids.shift || raise("unexpected identifier request") }
  end
end
