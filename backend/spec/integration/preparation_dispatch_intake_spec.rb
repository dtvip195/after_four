require "rails_helper"
require_relative "../domains/orders/application/support/application_fakes"

RSpec.describe "Preparation Dispatch intake" do
  self.use_transactional_tests = false

  let(:now) { Time.utc(2026, 12, 5, 13, 0, 0) }

  before { cleanup_intake_evidence! }
  after { cleanup_intake_evidence! }

  it "atomically creates one Ticket per Dispatch with one Item per immutable Order Item and system Audit" do
    source = create_supported_source("success")

    first = accept(source)
    replay = accept(source, invocation_id: SecureRandom.uuid)

    expect(first).not_to be_replayed
    expect(replay).to be_replayed
    expect(replay.ticket.id).to eq(first.ticket.id)
    expect(Preparation::Infrastructure::Persistence::PreparationTicketRecord.count).to eq(1)
    expect(Preparation::Infrastructure::Persistence::PreparationItemRecord.count).to eq(1)
    expect(first.ticket.items.first).to have_attributes(
      source_order_item_id: source.fetch(:order).items.first.id,
      product_name: "Cold Brew",
      quantity: 2
    )
    expect(source.fetch(:dispatch).reload).to have_attributes(status: "dispatched", dispatched_at: now + 4)
    expect(source.fetch(:event).reload).to have_attributes(status: "published", published_at: now + 4)

    audit = Platform::AuditEvidence::Infrastructure::Persistence::OrganizationEventRecord.find_by!(
      producer_key: "preparation.dispatch_consumer",
      event_type: "preparation.ticket.created",
      target_id: first.ticket.id
    )
    expect(audit).to have_attributes(
      actor_type: "system",
      actor_user_id: nil,
      system_producer_key: "preparation.dispatch_consumer",
      system_producer_version: 1,
      system_invocation_id: source.fetch(:invocation_id)
    )
    expect(audit.metadata).to include(
      "dispatch_reference" => source.fetch(:dispatch).id.to_s,
      "outbox_event_reference" => source.fetch(:event).id.to_s,
      "source_snapshot_fingerprint" => first.ticket.source_snapshot_fingerprint
    )
  end

  it "rolls Ticket, Items, Dispatch, Outbox, and Audit back when canonical Audit append fails" do
    source = create_supported_source("audit-failure")
    install_audit_failure!

    expect { accept(source) }
      .to raise_error(Platform::AuditEvidence::Application::Errors::StorageUnavailable)

    expect(Preparation::Infrastructure::Persistence::PreparationTicketRecord.count).to eq(0)
    expect(Preparation::Infrastructure::Persistence::PreparationItemRecord.count).to eq(0)
    expect(source.fetch(:dispatch).reload.status).to eq("pending")
    expect(source.fetch(:event).reload.status).to eq("pending")
    expect(
      Platform::AuditEvidence::Infrastructure::Persistence::OrganizationEventRecord.where(
        producer_key: "preparation.dispatch_consumer"
      )
    ).to be_empty

    remove_audit_failure!
    expect(accept(source)).not_to be_replayed
  ensure
    remove_audit_failure!
  end

  it "serializes two independent consumers without duplicate Ticket or Item evidence" do
    source = create_supported_source("concurrent")
    start = Queue.new
    racers = 2.times.map do
      Thread.new do
        ActiveRecord::Base.connection_pool.with_connection do
          start.pop
          accept(source)
        end
      end
    end
    2.times { start << true }

    results = racers.map(&:value)

    expect(results.map(&:replayed)).to contain_exactly(false, true)
    expect(results.map { |result| result.ticket.id }.uniq.length).to eq(1)
    expect(Preparation::Infrastructure::Persistence::PreparationTicketRecord.count).to eq(1)
    expect(Preparation::Infrastructure::Persistence::PreparationItemRecord.count).to eq(1)
    expect(
      Platform::AuditEvidence::Infrastructure::Persistence::OrganizationEventRecord.where(
        producer_key: "preparation.dispatch_consumer"
      ).count
    ).to eq(1)
  ensure
    racers&.each(&:join)
  end

  private

  def accept(source, invocation_id: source.fetch(:invocation_id))
    PreparationComposition.accept_dispatch(
      outbox_event_id: source.fetch(:event).id.to_s,
      system_invocation_id: invocation_id,
      clock: -> { now + 4 }
    )
  end

  def create_supported_source(label)
    branch = ensure_order_branch_record(OrderingApplicationSpecSupport::BRANCH_ID)
    actor_id = OrderingApplicationSpecSupport::ACTOR_ID
    create_authorization = issue_order_command_authorization(
      operation: :draft_create,
      actor_id: actor_id,
      branch: branch,
      authorized_at: now
    )
    draft = OrderingComposition.create_draft_use_case(clock: -> { now }).call(
      authorization: create_authorization,
      channel: "takeaway",
      currency_code: "VND",
      idempotency_key: "prep-intake-create-#{label}"
    )
    quote_gateway = OrderingApplicationSpecSupport::CommercialQuoteGatewayFake.new
    quote_gateway.result = OrderingApplicationSpecSupport.accepted_quote_result(at: now + 1)
    dependencies = OrderingComposition.dependencies
    add_authorization = issue_order_command_authorization(
      operation: :item_add,
      actor_id: actor_id,
      branch: branch,
      authorized_at: now + 1
    )
    added = Orders::Application::UseCases::AddItem.new(
      order_repository: dependencies.order_repository,
      quote_gateway: quote_gateway,
      receipt_repository: dependencies.receipt_repository,
      commercial_transition_boundary: dependencies.commercial_transition_boundary,
      audit_log: dependencies.audit_log,
      unit_of_work: dependencies.unit_of_work,
      id_generator: -> { SecureRandom.uuid },
      clock: -> { now + 1 }
    ).call(
      authorization: add_authorization,
      order_id: draft.order.id.to_s,
      variant_id: quote_gateway.result.quote.variant_id,
      selections: {},
      quantity: 2,
      note: "Mang đi",
      idempotency_key: "prep-intake-item-#{label}",
      expected_version: draft.order.lock_version
    )
    confirm_authorization = issue_order_command_authorization(
      operation: :confirm,
      actor_id: actor_id,
      branch: branch,
      authorized_at: now + 2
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
      clock: -> { now + 2 }
    ).call(
      authorization: confirm_authorization,
      order_id: added.order.id.to_s,
      idempotency_key: "prep-intake-confirm-#{label}",
      expected_version: added.order.lock_version
    )
    dispatch_snapshot = PreparationComposition.settlement_dispatch_gateway.request_for_settlement(
      order_id: confirmed.order.id.to_s,
      payment_id: confirmed.payment_reference,
      branch_id: branch.id.to_s,
      now: now + 3
    )
    dispatch = Preparation::Infrastructure::Persistence::DispatchRecord.find(dispatch_snapshot.id)
    event = OutboxEvent.find_by!(aggregate_id: dispatch.id, event_type: "preparation.dispatch_requested")
    {
      order: confirmed.order,
      dispatch: dispatch,
      event: event,
      invocation_id: SecureRandom.uuid
    }
  end

  def install_audit_failure!
    ActiveRecord::Base.connection.execute <<~SQL
      CREATE FUNCTION fail_preparation_system_audit() RETURNS trigger AS $$
      BEGIN
        IF NEW.producer_key = 'preparation.dispatch_consumer' THEN
          RAISE EXCEPTION 'injected preparation system audit failure';
        END IF;
        RETURN NEW;
      END;
      $$ LANGUAGE plpgsql;
      CREATE TRIGGER fail_preparation_system_audit
      BEFORE INSERT ON public.organization_audit_events
      FOR EACH ROW EXECUTE FUNCTION fail_preparation_system_audit();
    SQL
  end

  def remove_audit_failure!
    ActiveRecord::Base.connection.execute(
      "DROP TRIGGER IF EXISTS fail_preparation_system_audit ON public.organization_audit_events"
    )
    ActiveRecord::Base.connection.execute("DROP FUNCTION IF EXISTS fail_preparation_system_audit()")
  end


  def cleanup_intake_evidence!
    remove_audit_failure!
    ActiveRecord::Base.connection.execute <<~SQL
      ALTER TABLE public.organization_audit_events
        DISABLE TRIGGER organization_audit_events_reject_truncate;
      ALTER TABLE public.audit_events DISABLE TRIGGER audit_events_reject_truncate;
      TRUNCATE TABLE public.organization_audit_events, public.audit_events,
        public.outbox_events, public.orders CASCADE;
      ALTER TABLE public.audit_events ENABLE TRIGGER audit_events_reject_truncate;
      ALTER TABLE public.organization_audit_events
        ENABLE TRIGGER organization_audit_events_reject_truncate;
    SQL
  end
end
