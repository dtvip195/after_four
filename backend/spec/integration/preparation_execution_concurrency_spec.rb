require "rails_helper"

RSpec.describe "Preparation execution concurrency", :concurrency do
  self.use_transactional_tests = false

  let(:now) { Time.utc(2026, 12, 5, 15, 0, 0) }

  before { cleanup_execution_evidence! }
  after { cleanup_execution_evidence! }

  it "coalesces two workers starting the same Item into one mutation and one replay" do
    source = create_execution_source("same-start")

    results = race do
      execute(
        operation: :item_start,
        source: source,
        item_id: source.fetch(:item_ids).first,
        key: "concurrent-same-item-start",
        expected_version: 0
      )
    end

    expect(results.map(&:replayed)).to contain_exactly(false, true)
    expect(results.map { |result| result.ticket.lock_version }).to eq([ 1, 1 ])
    expect(source.fetch(:ticket).reload).to have_attributes(status: "in_progress", lock_version: 1)
    expect(receipts_for(source).count).to eq(1)
  end

  it "coalesces two workers completing the same Item without losing its start evidence" do
    source = create_execution_source("same-complete")
    item_id = source.fetch(:item_ids).first
    execute(
      operation: :item_start,
      source: source,
      item_id: item_id,
      key: "sequential-item-start-before-race",
      expected_version: 0
    )

    results = race do
      execute(
        operation: :item_complete,
        source: source,
        item_id: item_id,
        key: "concurrent-same-item-complete",
        expected_version: 1
      )
    end

    expect(results.map(&:replayed)).to contain_exactly(false, true)
    item = Preparation::Infrastructure::Persistence::PreparationItemRecord.find(item_id)
    expect(item).to have_attributes(status: "completed", started_at: now, completed_at: now)
    expect(item.started_by_actor_id).to eq(source.fetch(:actor).id)
    expect(item.completed_by_actor_id).to eq(source.fetch(:actor).id)
    expect(source.fetch(:ticket).reload.lock_version).to eq(2)
  end

  it "serializes different Item progress at the Ticket aggregate boundary" do
    source = create_execution_source("different-items")
    outcomes = race(capture_errors: true) do |worker|
      execute(
        operation: :item_start,
        source: source,
        item_id: source.fetch(:item_ids).fetch(worker),
        key: "concurrent-different-item-#{worker}",
        expected_version: 0
      )
    end

    expect(outcomes.count { |outcome| outcome.respond_to?(:replayed) }).to eq(1)
    loser = outcomes.find { |outcome| outcome.is_a?(Preparation::Domain::Errors::RuleViolation) }
    expect(loser).to have_attributes(code: "concurrent_modification")

    pending_item = source.fetch(:item_ids).find do |item_id|
      Preparation::Infrastructure::Persistence::PreparationItemRecord.find(item_id).status == "queued"
    end
    execute(
      operation: :item_start,
      source: source,
      item_id: pending_item,
      key: "serialized-different-item-retry",
      expected_version: 1
    )

    expect(
      Preparation::Infrastructure::Persistence::PreparationItemRecord
        .where(id: source.fetch(:item_ids)).pluck(:status)
    ).to contain_exactly("in_progress", "in_progress")
    expect(source.fetch(:ticket).reload.lock_version).to eq(2)
  end

  it "coalesces two workers explicitly completing the same fully prepared Ticket" do
    source = create_execution_source("same-ticket-complete")
    source.fetch(:item_ids).each do |item_id|
      version = source.fetch(:ticket).reload.lock_version
      execute(
        operation: :item_start,
        source: source,
        item_id: item_id,
        key: "prepare-ticket-start-#{item_id}",
        expected_version: version
      )
      execute(
        operation: :item_complete,
        source: source,
        item_id: item_id,
        key: "prepare-ticket-complete-#{item_id}",
        expected_version: version + 1
      )
    end
    expected_version = source.fetch(:ticket).reload.lock_version

    results = race do
      execute(
        operation: :ticket_complete,
        source: source,
        key: "concurrent-same-ticket-complete",
        expected_version: expected_version
      )
    end

    expect(results.map(&:replayed)).to contain_exactly(false, true)
    expect(source.fetch(:ticket).reload).to have_attributes(
      status: "completed",
      lock_version: expected_version + 1,
      completed_by_actor_id: source.fetch(:actor).id
    )
    expect(receipts_for(source).where(operation_type: "ticket_complete").count).to eq(1)
  end

  private

  def race(capture_errors: false)
    gate = Queue.new
    workers = 2.times.map do |worker|
      Thread.new do
        ActiveRecord::Base.connection_pool.with_connection do
          gate.pop
          yield worker
        rescue StandardError => error
          raise unless capture_errors

          error
        end
      end
    end
    2.times { gate << true }
    workers.map(&:value)
  ensure
    workers&.each(&:join)
  end

  def execute(operation:, source:, key:, expected_version:, item_id: nil)
    command_class = {
      item_start: Preparation::Application::UseCases::StartPreparationItem,
      item_complete: Preparation::Application::UseCases::CompletePreparationItem,
      ticket_complete: Preparation::Application::UseCases::CompletePreparationTicket
    }.fetch(operation)
    command_class.new(
      ticket_repository: Preparation::Infrastructure::Persistence::ActiveRecordPreparationTicketRepository.new,
      receipt_repository: Preparation::Infrastructure::Persistence::ActiveRecordExecutionReceiptRepository.new,
      audit_log: NoopExecutionAudit.new,
      unit_of_work: PreparationExecutionTransactionAdapter.new,
      transition_boundary: NoopTransitionBoundary.new,
      clock: -> { now }
    ).call(
      authorization: authorization_for(operation, source),
      ticket_id: source.fetch(:ticket).id,
      item_id: item_id,
      idempotency_key: key,
      expected_version: expected_version
    )
  end

  def authorization_for(operation, source)
    Preparation::Application::Contracts::CommandAuthorization.__send__(
      :issue,
      operation: operation,
      actor_id: source.fetch(:actor).id,
      organization_id: source.fetch(:organization).id,
      branch_id: source.fetch(:branch).id,
      session_id: SecureRandom.uuid,
      correlation_id: SecureRandom.uuid,
      capability: "pos.preparation.work.execute",
      authority_kind: :owner,
      role_assignment_reference: SecureRandom.uuid,
      employee_reference: nil,
      assurance_reference: SecureRandom.uuid,
      authorized_at: now - 60
    )
  end

  def create_execution_source(label)
    organization = create(:organization_record)
    (@created_organization_ids ||= []) << organization.id
    brand = create(:brand_record, organization: organization)
    branch = create(:branch_record, brand: brand)
    actor = create(:identity_user_record, organization_id: organization.id)
    order = create_order_draft_record(
      actor_id: actor.id,
      branch_id: branch.id,
      channel: "takeaway",
      total_amount: 80_000,
      currency_code: "VND",
      idempotency_key: "execution-concurrency-draft-#{label}",
      now: now - 300
    )
    order = confirm_order_record(
      order_id: order.id,
      actor_id: actor.id,
      idempotency_key: "execution-concurrency-confirm-#{label}",
      expected_version: order.lock_version,
      now: now - 290
    )
    items = create_source_items(order)
    dispatch = Preparation::Infrastructure::Persistence::DispatchRecord.create!(
      order_id: order.id,
      payment_id: payment_for(order).id,
      branch_id: branch.id,
      status: "pending",
      idempotency_key: "execution-concurrency-dispatch-#{label}",
      requested_at: now - 280,
      created_at: now - 280,
      updated_at: now - 280
    )
    ticket = Preparation::Domain::Aggregates::PreparationTicket.queued(
      id: SecureRandom.uuid,
      dispatch_id: dispatch.id,
      order_id: order.id,
      organization_id: organization.id,
      branch_id: branch.id,
      order_number: order.order_number,
      source_snapshot_fingerprint: "c" * 64,
      items: items.map { |item| preparation_item_attributes(item) },
      accepted_at: now - 270
    )
    Preparation::Infrastructure::Persistence::ActiveRecordPreparationTicketRepository.new.add(ticket)
    record = Preparation::Infrastructure::Persistence::PreparationTicketRecord.find(ticket.id)
    {
      organization: organization,
      branch: branch,
      actor: actor,
      ticket: record,
      item_ids: record.preparation_item_records.order(:created_at, :id).pluck(:id)
    }
  end

  def create_source_items(order)
    ids = 2.times.map { SecureRandom.uuid }
    attributes = ids.each_with_index.map do |id, sequence|
      {
        id: id,
        order_id: order.id,
        category_id: SecureRandom.uuid,
        category_name_snapshot: "Coffee",
        product_id: SecureRandom.uuid,
        product_name_snapshot: "Product #{sequence}",
        variant_id: SecureRandom.uuid,
        variant_name_snapshot: "Regular",
        modifier_snapshot: [],
        price_version_id: SecureRandom.uuid,
        publication_decision_reference: SecureRandom.uuid,
        unit_price_amount: 40_000,
        quantity: 1,
        line_total_amount: 40_000,
        currency_code: "VND",
        menu_revision: 1,
        quote_evaluated_at: now - 291,
        quote_accepted_at: now - 291,
        quote_evidence_fingerprint: "b" * 64,
        note: nil,
        confirmed_at: now - 290,
        created_at: now - 290 + sequence,
        updated_at: now - 290 + sequence
      }
    end
    Orders::Infrastructure::Persistence::OrderItemRecord.insert_all!(attributes)
    Orders::Infrastructure::Persistence::OrderItemRecord.where(id: ids).order(:created_at, :id).to_a
  end

  def preparation_item_attributes(item)
    {
      id: SecureRandom.uuid,
      source_order_item_id: item.id,
      product_id: item.product_id,
      product_name: item.product_name_snapshot,
      variant_id: item.variant_id,
      variant_name: item.variant_name_snapshot,
      modifier_snapshot: item.modifier_snapshot,
      source_confirmed_at: item.confirmed_at,
      source_price_version_id: item.price_version_id,
      source_publication_decision_reference: item.publication_decision_reference,
      source_quote_evidence_fingerprint: item.quote_evidence_fingerprint,
      quantity: item.quantity,
      note: item.note,
      created_at: item.created_at
    }
  end

  def receipts_for(source)
    Preparation::Infrastructure::Persistence::PreparationExecutionReceiptRecord.where(
      preparation_ticket_id: source.fetch(:ticket).id
    )
  end

  def cleanup_execution_evidence!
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
    organization_ids = @created_organization_ids || []
    brand_ids = Organization::Infrastructure::Persistence::BrandRecord
      .where(organization_id: organization_ids)
      .pluck(:id)
    Identity::Infrastructure::Persistence::UserRecord.where(organization_id: organization_ids).delete_all
    Organization::Infrastructure::Persistence::BranchRecord.where(brand_id: brand_ids).delete_all
    connection = ActiveRecord::Base.connection
    connection.execute("ALTER TABLE public.organizations DISABLE TRIGGER ALL")
    begin
      ActiveRecord::Base.transaction do
        Organization::Infrastructure::Persistence::OrganizationRecord.where(id: organization_ids).delete_all
        Organization::Infrastructure::Persistence::BrandRecord.where(id: brand_ids).delete_all
      end
    ensure
      connection.execute("ALTER TABLE public.organizations ENABLE TRIGGER ALL")
    end
    @created_organization_ids = []
  end

  class NoopExecutionAudit
    %i[item_started item_completed ticket_completed].each do |operation|
      define_method(operation) { |**| Object.new }
    end
  end

  class NoopTransitionBoundary
    def open_execution(**) = nil
    def complete_execution(**) = nil
  end
end
