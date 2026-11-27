require "rails_helper"

RSpec.describe Platform::AuditEvidence::Application::Append do
  subject(:use_case) do
    described_class.new(
      registration_registry: registration_registry,
      appender: appender,
      identifier_source: -> { event_id }
    )
  end

  let(:event_id) { "00000000-0000-4000-8000-000000000010" }
  let(:registration_registry) { instance_double(Platform::AuditEvidence::Application::Ports::RegistrationRegistry) }
  let(:appender) { instance_double(Platform::AuditEvidence::Application::Ports::Appender) }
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

  it "fails closed without invoking persistence when the operation is not registered" do
    allow(registration_registry).to receive(:fetch).with(:record_test_event).and_return(nil)
    allow(appender).to receive(:append)

    expect { use_case.call(request:) }
      .to raise_error(Platform::AuditEvidence::Application::Errors::EventNotApproved)
    expect(appender).not_to have_received(:append)
  end

  it "assigns the event identifier and delegates only an approved registration" do
    registration = Platform::AuditEvidence::Domain::Registration.new(
      registration_id: "00000000-0000-4000-8000-000000000003",
      failure_class: "atomic_fail_closed",
      producer_key: "test.producer",
      event_type: "test.event",
      event_version: 1
    )
    receipt = instance_double(Platform::AuditEvidence::Application::Contracts::PendingAppendReceipt)

    allow(registration_registry).to receive(:fetch).with(:record_test_event).and_return(registration)
    allow(appender).to receive(:append).and_return(receipt)

    expect(use_case.call(request:)).to be(receipt)
    expect(appender).to have_received(:append).with(
      event_id: event_id,
      registration: registration,
      request: request
    )
  end
end
