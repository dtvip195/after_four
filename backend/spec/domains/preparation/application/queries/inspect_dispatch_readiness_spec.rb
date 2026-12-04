require "rails_helper"

RSpec.describe Preparation::Application::Queries::InspectDispatchReadiness do
  let(:now) { Time.utc(2026, 12, 5, 16, 0, 0) }
  let(:snapshot_source) { SnapshotSourceFake.new }

  it "classifies ready, accepted, processing, and stuck work from retained identities" do
    candidates = [
      candidate(dispatch_id: uuid(1)),
      candidate(dispatch_id: uuid(2), ticket_id: uuid(22), dispatch_status: "dispatched", outbox_status: "published"),
      candidate(
        dispatch_id: uuid(3),
        attempt_number: 1,
        attempt_status: "started",
        attempt_started_at: now - 5.minutes
      ),
      candidate(
        dispatch_id: uuid(4),
        attempt_number: 1,
        attempt_status: "started",
        attempt_started_at: now - 20.minutes
      )
    ]
    query = described_class.new(
      reader: ReaderFake.new(candidates),
      order_snapshot_source: snapshot_source,
      clock: -> { now }
    )

    result = query.call(limit: 4)

    expect(result.items.map(&:classification)).to eq(
      %w[pending_outbox accepted_ticket processing stuck_processing]
    )
    expect(result.items.map(&:overdue)).to eq([ true, false, false, true ])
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
      %w[retryable_failure unsupported_source evidence_integrity_failure]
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

    expect(item.classification).to eq("evidence_integrity_failure")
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

  private

  def candidate(**overrides)
    defaults = {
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
      failure_reference: nil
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

    def list(limit:)
      @candidates.first(limit)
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
      results.fetch(order_id) do
        Preparation::Application::Ports::OrderSnapshotSource::Result.found(Object.new)
      end
    end
  end
end
