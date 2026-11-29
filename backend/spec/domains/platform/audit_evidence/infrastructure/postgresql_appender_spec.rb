require "rails_helper"

RSpec.describe Platform::AuditEvidence::Infrastructure::PostgresqlAppender do
  subject(:appender) do
    described_class.new(connection: connection, transaction: transaction, capability: capability)
  end

  let(:connection) { instance_double(ActiveRecord::ConnectionAdapters::PostgreSQLAdapter, raw_connection: raw_connection) }
  let(:raw_connection) { instance_double(PG::Connection) }
  let(:transaction) { instance_double(ActiveRecord::Transaction) }
  let(:capability) { instance_double(Platform::AuditEvidence::Infrastructure::TransactionParticipationCapability) }
  let(:registration) do
    Platform::AuditEvidence::Domain::Registration.new(
      registration_id: "00000000-0000-4000-8000-000000000003",
      failure_class: "atomic_fail_closed",
      producer_key: "test.producer",
      event_type: "test.event",
      event_version: 1
    )
  end
  let(:request) do
    Platform::AuditEvidence::Application::Contracts::AppendRequest.new(
      organization_reference: Platform::AuditEvidence::Domain::OrganizationReference.new(
        "00000000-0000-4000-8000-000000000001"
      ),
      actor_evidence: Platform::AuditEvidence::Domain::HumanActorEvidence.new(
        user_id: "00000000-0000-4000-8000-000000000002",
        session_id: nil
      ),
      producer_operation: :record_test_event,
      event_draft: Platform::AuditEvidence::Domain::EventDraft.new(
        stable_attempt_key: "attempt-1",
        occurred_at: Time.utc(2026, 11, 27),
        target_type: nil,
        target_id: nil,
        correlation_id: nil,
        causation_id: nil,
        outcome: "recorded",
        metadata: {}
      )
    )
  end

  before { allow(capability).to receive(:verify!).and_return(true) }

  it "verifies transaction identity immediately before parameterized SQL and returns a pending receipt" do
    result = instance_double(PG::Result)
    allow(result).to receive(:first).and_return(
      "event_id" => "00000000-0000-4000-8000-000000000010",
      "recorded_at" => "2026-11-27 00:00:01+00",
      "disposition" => "inserted_in_current_transaction"
    )
    allow(raw_connection).to receive(:exec_params).and_return(result)

    receipt = appender.append(
      event_id: "00000000-0000-4000-8000-000000000010",
      registration: registration,
      request: request
    )

    expect(capability).to have_received(:verify!).with(connection: connection, transaction: transaction).ordered
    expect(raw_connection).to have_received(:exec_params).ordered
    expect(receipt).to have_attributes(
      event_id: "00000000-0000-4000-8000-000000000010",
      disposition: :inserted_in_current_transaction,
      stable_attempt_key: "attempt-1"
    )
  end

  it "maps AUE01 from structured diagnostics without parsing messages" do
    error = pg_error("AUE01")
    allow(raw_connection).to receive(:exec_params).and_raise(error)

    expect do
      appender.append(event_id: SecureRandom.uuid, registration: registration, request: request)
    end.to raise_error(Platform::AuditEvidence::Application::Errors::EventNotApproved)
  end

  def pg_error(sqlstate)
    result = instance_double(PG::Result)
    allow(result).to receive(:error_field).with(PG::Result::PG_DIAG_SQLSTATE).and_return(sqlstate)
    PG::RaiseException.new.tap { |error| allow(error).to receive(:result).and_return(result) }
  end
end
