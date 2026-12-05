require "rails_helper"
require_relative "../domains/orders/application/support/application_fakes"

RSpec.describe "Preparation Dispatch intake" do
  include ActiveJob::TestHelper

  self.use_transactional_tests = false

  let(:now) { 10.minutes.ago.change(usec: 0) }

  before { cleanup_intake_evidence! }
  after { cleanup_intake_evidence! }

  it "atomically creates one Ticket per Dispatch with one Item per immutable Order Item and system Audit" do
    source = create_supported_source("success")

    first = accept(source)
    replay = accept_replay(source)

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
    expect(
      Preparation::Infrastructure::Persistence::DispatchAttemptRecord
        .where(preparation_dispatch_id: source.fetch(:dispatch).id)
        .pluck(:status)
    ).to eq(%w[succeeded succeeded])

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
      system_invocation_id: source.fetch(:event).id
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
      .to raise_error(Preparation::Application::Errors::DispatchIntakeFailure) do |error|
        expect(error).to have_attributes(
          code: "intake_dependency_unavailable",
          classification: :transient
        )
      end

    expect(Preparation::Infrastructure::Persistence::PreparationTicketRecord.count).to eq(0)
    expect(Preparation::Infrastructure::Persistence::PreparationItemRecord.count).to eq(0)
    expect(source.fetch(:dispatch).reload.status).to eq("pending")
    expect(source.fetch(:event).reload.status).to eq("pending")
    expect(
      Platform::AuditEvidence::Infrastructure::Persistence::OrganizationEventRecord.where(
        producer_key: "preparation.dispatch_consumer"
      )
    ).to be_empty
    expect(
      Preparation::Infrastructure::Persistence::DispatchAttemptRecord
        .where(preparation_dispatch_id: source.fetch(:dispatch).id)
        .pick(:status, :failure_classification, :error_code)
    ).to eq([ "failed", "transient", "intake_dependency_unavailable" ])

    remove_audit_failure!
    source.fetch(:event).update_columns(available_at: 1.second.ago)
    expect(accept(source, at: now + 10)).not_to be_replayed
  ensure
    remove_audit_failure!
  end

  it "records a malformed found snapshot as a transient failure through the real repository" do
    source = create_supported_source("malformed-found-snapshot")
    work = claim(source)
    malformed_source = instance_double(
      Preparation::Application::Ports::OrderSnapshotSource,
      fetch_for_acceptance:
        Preparation::Application::Ports::OrderSnapshotSource::Result.found(Object.new)
    )
    allow(PreparationOrdersSnapshotSource).to receive(:new).and_return(malformed_source)

    expect { accept_work(work, at: now + 4) }
      .to raise_error(Preparation::Application::Errors::DispatchIntakeFailure) do |error|
        expect(error).to have_attributes(
          code: "intake_dependency_unavailable",
          classification: :transient
        )
      end

    attempt = Preparation::Infrastructure::Persistence::DispatchAttemptRecord.find(work.attempt_id)
    expect(attempt).to have_attributes(
      status: "failed",
      failure_classification: "transient",
      error_code: "intake_dependency_unavailable"
    )
    evidence = ActiveRecord::Base.connection.select_one(<<~SQL)
      SELECT classification, error_code, source_snapshot_fingerprint
        FROM public.preparation_dispatch_failure_evidence
       WHERE dispatch_attempt_id = #{ActiveRecord::Base.connection.quote(work.attempt_id)}::uuid
    SQL
    expect(evidence).to include(
      "classification" => "transient",
      "error_code" => "intake_dependency_unavailable",
      "source_snapshot_fingerprint" => nil
    )
  end

  it "serializes two independent consumers without duplicate Ticket or Item evidence" do
    source = create_supported_source("concurrent")
    work = claim(source)
    start = Queue.new
    racers = 2.times.map do
      Thread.new do
        ActiveRecord::Base.connection_pool.with_connection do
          start.pop
          begin
            accept_work(work, at: now + 4)
          rescue StandardError => error
            error
          end
        end
      end
    end
    2.times { start << true }

    results = racers.map(&:value)

    successes = results.grep(Preparation::Application::UseCases::AcceptDispatch::Result)
    failures = results.grep(StandardError)
    expect(successes.map(&:replayed)).to eq([ false ])
    expect(failures.length).to eq(1)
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

  it "does not reschedule active evidence unless the existing Outbox identity is explicitly requeued" do
    source = create_supported_source("scheduler")
    source.fetch(:event).update_columns(available_at: 3.minutes.ago)
    clear_enqueued_jobs

    expect { SchedulePreparationDispatchIntakeJob.perform_now }
      .to have_enqueued_job(ConsumePreparationDispatchOutboxJob).exactly(:once)

    attempt_repository = Preparation::Infrastructure::Persistence::ActiveRecordDispatchAttemptRepository.new
    attempt_record = Preparation::Infrastructure::Persistence::DispatchAttemptRecord
      .where(outbox_event_id: source.fetch(:event).id)
      .order(attempt_number: :desc)
    attempt_id, lease_token = attempt_record.pick(:id, :lease_token)
    attempt = attempt_repository.active(
      attempt_id:,
      lease_token:,
      now: Time.current
    )
    clear_enqueued_jobs
    expect { SchedulePreparationDispatchIntakeJob.perform_now }
      .not_to have_enqueued_job(ConsumePreparationDispatchOutboxJob)

    attempt_repository.fail(
      attempt_id: attempt.id,
      lease_token:,
      classification: :transient,
      error_code: "order_snapshot_unavailable",
      failure_reference: SecureRandom.uuid
    )
    Preparation::Infrastructure::Adapters::ActiveRecordOutbox.new.requeue_dispatch(
      dispatch_id: source.fetch(:dispatch).id,
      now: 1.second.ago
    )
    clear_enqueued_jobs
    expect { SchedulePreparationDispatchIntakeJob.perform_now }
      .to have_enqueued_job(ConsumePreparationDispatchOutboxJob).exactly(:once)
  end

  it "protects an active worker and reclaims only an expired fenced lease" do
    source = create_supported_source("lease-recovery")
    first = claim(source, at: now + 4)
    scheduler = ->(at) do
      PreparationComposition.schedule_dispatch_intake_use_case(clock: -> { at }).call(limit: 100)
    end

    expect(scheduler.call(now + 1.minute)).to be_empty

    force_expire_attempt!(first.attempt_id)
    second = scheduler.call(Time.current).find do |work|
      work.outbox_event_id == source.fetch(:event).id.to_s
    end
    expect(second).not_to be_nil
    expect(second.attempt_id).not_to eq(first.attempt_id)
    expect(
      Preparation::Infrastructure::Persistence::DispatchAttemptRecord.find(first.attempt_id)
    ).to have_attributes(
      status: "failed",
      failure_classification: "transient",
      error_code: "worker_lease_expired"
    )
  end

  it "quarantines exhausted delivery work once and keeps it visible to readiness" do
    source = create_supported_source("retry-exhaustion")
    repository = Preparation::Infrastructure::Persistence::ActiveRecordDispatchAttemptRepository.new
    at = now + 4

    Preparation::Application::DispatchRecoveryPolicy::MAXIMUM_ATTEMPTS.times do
      source.fetch(:event).update_columns(available_at: 1.second.ago)
      work = claim(source, at: at)
      repository.fail(
        attempt_id: work.attempt_id,
        lease_token: work.lease_token,
        classification: :transient,
        error_code: "order_snapshot_unavailable",
        failure_reference: SecureRandom.uuid
      )
      at += 2.seconds
    end

    source.fetch(:event).update_columns(available_at: 1.second.ago)
    expect(
      PreparationComposition.schedule_dispatch_intake_use_case(clock: -> { Time.current }).call(limit: 100)
    ).to be_empty
    quarantine = Preparation::Infrastructure::Persistence::DispatchQuarantineRecord.find_by!(
      outbox_event_id: source.fetch(:event).id
    )
    expect(quarantine).to have_attributes(reason_code: "retry_budget_exhausted")
    expect(
      PreparationComposition.schedule_dispatch_intake_use_case(clock: -> { at + 1.minute })
        .call(limit: 100)
    ).to be_empty
    readiness = PreparationComposition.dispatch_readiness_query(clock: -> { at + 1.minute })
      .call(limit: 100).items.find { |item| item.outbox_event_id == source.fetch(:event).id.to_s }
    expect(readiness).to have_attributes(
      classification: "quarantined",
      quarantine_reason: "retry_budget_exhausted"
    )
  end

  it "rejects mutation and deletion of terminal intake attempt evidence" do
    source = create_supported_source("attempt-tamper")
    accept(source)
    attempt = Preparation::Infrastructure::Persistence::DispatchAttemptRecord.find_by!(
      preparation_dispatch_id: source.fetch(:dispatch).id
    )

    expect { attempt.update_columns(error_code: "forged") }
      .to raise_error(ActiveRecord::StatementInvalid, /preparation_dispatch_attempt_immutable/)
    expect { attempt.delete }
      .to raise_error(ActiveRecord::StatementInvalid, /preparation_dispatch_attempt_immutable/)
  end

  it "observes source-ready pending work and the same accepted Ticket without mutating either" do
    source = create_supported_source("readiness")
    query = PreparationComposition.dispatch_readiness_query(clock: -> { now + 10.minutes })

    pending = query.call(limit: 100).items.find do |item|
      item.dispatch_id == source.fetch(:dispatch).id.to_s
    end
    expect(pending).to have_attributes(
      classification: "pending_outbox",
      ticket_id: nil,
      overdue: false
    )

    accepted = accept(source)
    completed = query.call(limit: 100).items.find do |item|
      item.dispatch_id == source.fetch(:dispatch).id.to_s
    end
    expect(completed).to have_attributes(
      classification: "accepted_ticket",
      ticket_id: accepted.ticket.id,
      overdue: false
    )
  end

  private

  def accept(source, at: now + 4)
    accept_work(claim(source, at: at), at: at)
  end

  def claim(source, at: now + 4)
    work = PreparationComposition.schedule_dispatch_intake_use_case(clock: -> { Time.current })
      .call(limit: 100)
      .find { |candidate| candidate.outbox_event_id == source.fetch(:event).id.to_s }
    raise "Preparation Dispatch was not claimable" unless work

    work
  end

  def accept_work(work, at:)
    PreparationComposition.accept_dispatch(
      outbox_event_id: work.outbox_event_id,
      attempt_id: work.attempt_id,
      lease_token: work.lease_token,
      clock: -> { at }
    )
  end

  def accept_replay(source, at: now + 5)
    event = source.fetch(:event)
    attempt_number = Preparation::Infrastructure::Persistence::DispatchAttemptRecord
      .where(outbox_event_id: event.id).maximum(:attempt_number).to_i + 1
    started_at = Time.current
    attempt = Preparation::Infrastructure::Persistence::DispatchAttemptRecord.create!(
      preparation_dispatch_id: source.fetch(:dispatch).id,
      outbox_event_id: event.id,
      attempt_number: attempt_number,
      status: "started",
      idempotency_key: "delivery/#{event.id}/#{attempt_number}",
      actor_type: "system",
      actor_id: nil,
      system_invocation_id: event.id,
      lease_token: SecureRandom.uuid,
      lease_owner: "preparation.dispatch_consumer",
      lease_expires_at: started_at + 2.minutes,
      heartbeat_at: started_at,
      started_at: started_at,
      created_at: started_at,
      updated_at: started_at
    )
    accept_work(
      Preparation::Application::UseCases::ScheduleDispatchIntake::WorkItem.new(
        outbox_event_id: event.id.to_s,
        attempt_id: attempt.id.to_s,
        lease_token: attempt.lease_token.to_s
      ),
      at: at
    )
  end

  def force_expire_attempt!(attempt_id)
    connection = ActiveRecord::Base.connection
    connection.execute(<<~SQL)
      ALTER TABLE public.preparation_dispatch_attempts
        DISABLE TRIGGER preparation_dispatch_attempts_protect_evidence;
      UPDATE public.preparation_dispatch_attempts
         SET started_at = clock_timestamp() - interval '3 minutes',
             heartbeat_at = clock_timestamp() - interval '3 minutes',
             lease_expires_at = clock_timestamp() - interval '1 minute'
       WHERE id = #{connection.quote(attempt_id)}::uuid;
      ALTER TABLE public.preparation_dispatch_attempts
        ENABLE TRIGGER preparation_dispatch_attempts_protect_evidence;
    SQL
  ensure
    connection&.execute(<<~SQL)
      ALTER TABLE public.preparation_dispatch_attempts
        ENABLE TRIGGER preparation_dispatch_attempts_protect_evidence
    SQL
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
    settlement = PaymentComposition.confirm_cash(
      order_id: confirmed.order.id.to_s,
      actor_id: actor_id,
      amount: confirmed.order.total.amount,
      currency_code: confirmed.order.total.currency_code,
      idempotency_key: "prep-intake-settlement-#{label}",
      clock: -> { now + 3 }
    )
    dispatch = Preparation::Infrastructure::Persistence::DispatchRecord.find(
      settlement.preparation_dispatch.id
    )
    event = OutboxEvent.find_by!(aggregate_id: dispatch.id, event_type: "preparation.dispatch_requested")
    {
      order: confirmed.order,
      dispatch: dispatch,
      event: event,
      invocation_id: event.id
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
