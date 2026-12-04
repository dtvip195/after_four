require "rails_helper"

RSpec.describe Preparation::Application::Queries::InspectDispatchReadiness do
  let(:now) { Time.utc(2026, 12, 5, 16, 0, 0) }
  let(:snapshot_source) { SnapshotSourceFake.new }

  it "classifies ready, accepted, actively leased, and stale work from retained identities" do
    candidates = [
      candidate(dispatch_id: uuid(1)),
      candidate(dispatch_id: uuid(2), ticket_id: uuid(22), dispatch_status: "dispatched", outbox_status: "published"),
      candidate(
        dispatch_id: uuid(3),
        attempt_number: 1,
        attempt_status: "started",
        attempt_started_at: now - 5.minutes,
        lease_expires_at: now + 1.minute
      ),
      candidate(
        dispatch_id: uuid(4),
        attempt_number: 1,
        attempt_status: "started",
        attempt_started_at: now - 20.minutes,
        lease_expires_at: now - 1.minute
      )
    ]
    query = described_class.new(
      reader: ReaderFake.new(candidates),
      order_snapshot_source: snapshot_source,
      clock: -> { now }
    )

    result = query.call(limit: 4)

    expect(result.items.map(&:classification)).to eq(
      %w[pending_outbox accepted_ticket actively_leased stale_lease]
    )
    expect(result.items.map(&:overdue)).to eq([ true, false, false, true ])
    expect(result.inspected_category_counts).to include(
      "ready" => 1,
      "accepted" => 1,
      "actively_leased" => 1,
      "stale" => 1
    )
    expect(snapshot_source.order_ids).to eq([ uuid(101) ])
  end

  it "preserves safe failure classifications and fails unsupported source evidence closed" do
    transient = candidate(
      dispatch_id: uuid(1),
      attempt_number: 2,
      attempt_status: "failed",
      attempt_started_at: now - 10.minutes,
      attempt_completed_at: now - 9.minutes,
      failure_classification: "transient",
      error_code: "order_snapshot_unavailable",
      failure_reference: uuid(90)
    )
    unsupported = candidate(dispatch_id: uuid(2), order_id: uuid(102))
    integrity = candidate(
      dispatch_id: uuid(3),
      attempt_number: 1,
      attempt_status: "failed",
      attempt_started_at: now - 3.minutes,
      attempt_completed_at: now - 2.minutes,
      failure_classification: "evidence_integrity",
      error_code: "outbox_payload_inconsistent",
      failure_reference: uuid(91)
    )
    snapshot_source.results[uuid(102)] = snapshot_result.unsupported
    query = described_class.new(
      reader: ReaderFake.new([ transient, unsupported, integrity ]),
      order_snapshot_source: snapshot_source,
      clock: -> { now }
    )

    items = query.call(limit: 3).items

    expect(items.map(&:classification)).to eq(
      %w[retryable_failure terminal_unsupported terminal_evidence_integrity]
    )
    expect(items.first).to have_attributes(
      attempt_number: 2,
      error_code: "order_snapshot_unavailable",
      failure_reference: uuid(90)
    )
  end

  it "fails a Ticket with non-terminal Dispatch evidence closed" do
    inconsistent = candidate(
      ticket_id: uuid(22),
      dispatch_status: "pending",
      outbox_status: "pending"
    )
    query = described_class.new(
      reader: ReaderFake.new([ inconsistent ]),
      order_snapshot_source: snapshot_source,
      clock: -> { now }
    )

    item = query.call(limit: 1).items.fetch(0)

    expect(item.classification).to eq("terminal_evidence_integrity")
    expect(snapshot_source.order_ids).to be_empty
  end

  it "rejects unbounded readiness scans" do
    query = described_class.new(
      reader: ReaderFake.new([]),
      order_snapshot_source: snapshot_source,
      clock: -> { now }
    )

    expect { query.call(limit: 101) }.to raise_error(ArgumentError, /limit is invalid/)
  end

  it "traverses more than 100 records without changing the observation boundary" do
    candidates = 105.times.map do |index|
      candidate(
        dispatch_id: uuid(index + 1),
        order_id: uuid(index + 1_000),
        cursor_source_id: uuid(index + 1),
        cursor_sort_at: now - 2.hours + index.seconds,
        requested_at: now - 2.hours + index.seconds
      )
    end
    query = described_class.new(
      reader: ReaderFake.new(candidates),
      order_snapshot_source: snapshot_source,
      clock: -> { now }
    )

    first = query.call(limit: 100)
    second = query.call(limit: 100, after: first.next_cursor)

    expect(first).to have_attributes(inspected_count: 100, complete: false, observed_at: now)
    expect(second).to have_attributes(inspected_count: 5, complete: true, observed_at: now)
    expect((first.items + second.items).map(&:dispatch_id)).to eq(candidates.map(&:dispatch_id))
  end

  it "reports quarantine before trying to resolve an invalid source identity" do
    quarantined = candidate(
      dispatch_id: nil,
      order_id: nil,
      branch_id: nil,
      dispatch_status: nil,
      quarantine_reason: "aggregate_type_invalid",
      quarantined_at: now - 1.minute
    )
    query = described_class.new(
      reader: ReaderFake.new([ quarantined ]),
      order_snapshot_source: snapshot_source,
      clock: -> { now }
    )

    result = query.call(limit: 1)

    expect(result.items.fetch(0)).to have_attributes(
      classification: "quarantined",
      quarantine_reason: "aggregate_type_invalid"
    )
    expect(result.inspected_category_counts.fetch("quarantined")).to eq(1)
    expect(snapshot_source.order_ids).to be_empty
  end

  it "keeps unrelated work visible when one source inspection raises" do
    broken = candidate(dispatch_id: uuid(1), order_id: uuid(101))
    healthy = candidate(
      dispatch_id: uuid(2),
      order_id: uuid(102),
      cursor_source_id: uuid(302)
    )
    snapshot_source.results[uuid(101)] = RuntimeError.new("source unavailable")
    query = described_class.new(
      reader: ReaderFake.new([ broken, healthy ]),
      order_snapshot_source: snapshot_source,
      clock: -> { now }
    )

    expect(query.call(limit: 2).items.map(&:classification)).to eq(
      %w[inspection_failure pending_outbox]
    )
  end

  private

  def candidate(**overrides)
    defaults = {
      cursor_sort_at: now - 30.minutes,
      cursor_source_kind: "event",
      cursor_source_id: uuid(301),
      dispatch_id: uuid(1),
      order_id: uuid(101),
      branch_id: uuid(201),
      dispatch_status: "pending",
      requested_at: now - 30.minutes,
      outbox_event_id: uuid(301),
      outbox_status: "pending",
      available_at: now - 30.minutes,
      ticket_id: nil,
      attempt_number: nil,
      attempt_status: nil,
      attempt_started_at: nil,
      attempt_completed_at: nil,
      failure_classification: nil,
      error_code: nil,
      failure_reference: nil,
      lease_owner: nil,
      lease_expires_at: nil,
      heartbeat_at: nil,
      quarantine_reason: nil,
      quarantined_at: nil
    }
    Preparation::Application::Contracts::DispatchRecoveryCandidate.new(**defaults.merge(overrides))
  end

  def snapshot_result
    Preparation::Application::Ports::OrderSnapshotSource::Result
  end

  def uuid(number)
    format("00000000-0000-4000-8000-%012d", number)
  end

  class ReaderFake
    def initialize(candidates)
      @candidates = candidates
    end

    def list(limit:, cursor:, observed_at:)
      start_index = if cursor
        @candidates.index { |candidate| candidate.cursor_source_id == cursor.source_id } + 1
      else
        0
      end
      available = @candidates.drop(start_index)
      candidates = available.first(limit)
      next_cursor = if available.length > limit
        last = candidates.last
        Preparation::Application::Contracts::DispatchRecoveryCursor.new(
          observed_at: observed_at,
          sort_at: last.cursor_sort_at,
          source_kind: last.cursor_source_kind,
          source_id: last.cursor_source_id
        )
      end
      Preparation::Application::Ports::DispatchRecoveryReader::Page.new(
        candidates: candidates,
        next_cursor: next_cursor
      )
    end
  end

  class SnapshotSourceFake
    attr_reader :results, :order_ids

    def initialize
      @results = {}
      @order_ids = []
    end

    def fetch(order_id:)
      order_ids << order_id
      result = results.fetch(order_id) do
        Preparation::Application::Ports::OrderSnapshotSource::Result.found(Object.new)
      end
      raise result if result.is_a?(Exception)

      result
    end
  end
end
