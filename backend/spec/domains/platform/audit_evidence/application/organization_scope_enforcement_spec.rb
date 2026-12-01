require "rails_helper"

RSpec.describe "Organization audit Application scope enforcement" do
  HostileOrganizationEventReader = Struct.new(:events) do
    def read_page(**) = events
    def read_bounded_range(**) = events
  end
  MalformedScopedOrganizationEvent = Class.new(
    Platform::AuditEvidence::Application::Contracts::OrganizationEvent
  ) do
    def organization_reference = nil
  end

  let(:organization_id) { uuid(1) }
  let(:other_organization_id) { uuid(2) }
  let(:from_recorded_at) { Time.utc(2026, 12, 1, 8, 0, 0) }
  let(:through_recorded_at) { Time.utc(2026, 12, 1, 9, 0, 0) }
  it "rejects a read result containing an event from another Organization" do
    events = [ organization_event(organization_id: other_organization_id) ]
    use_case = Platform::AuditEvidence::Application::ReadOrganizationEvents.new(
      reader: HostileOrganizationEventReader.new(events)
    )

    expect do
      use_case.call(authorization: access_authorization(:read))
    end.to raise_error(Platform::AuditEvidence::Application::Errors::StorageUnavailable)
  end

  it "rejects a mixed-Organization read result without filtering it" do
    events = [
      organization_event(organization_id: organization_id, event_number: 20),
      organization_event(organization_id: other_organization_id, event_number: 30)
    ]
    use_case = Platform::AuditEvidence::Application::ReadOrganizationEvents.new(
      reader: HostileOrganizationEventReader.new(events)
    )

    expect do
      use_case.call(authorization: access_authorization(:read))
    end.to raise_error(Platform::AuditEvidence::Application::Errors::StorageUnavailable)
  end

  it "rejects a read event with a missing Organization identity" do
    malformed = MalformedScopedOrganizationEvent.new(
      **organization_event_attributes(organization_id: organization_id, event_number: 40)
    )
    use_case = Platform::AuditEvidence::Application::ReadOrganizationEvents.new(
      reader: HostileOrganizationEventReader.new([ malformed ])
    )

    expect do
      use_case.call(authorization: access_authorization(:read))
    end.to raise_error(Platform::AuditEvidence::Application::Errors::StorageUnavailable)
  end

  it "rejects an export result containing an event from another Organization" do
    use_case = Platform::AuditEvidence::Application::BuildOrganizationExport.new(
      reader: HostileOrganizationEventReader.new([
        organization_event(organization_id: other_organization_id)
      ])
    )

    expect do
      use_case.call(
        authorization: access_authorization(:export),
        from_recorded_at: from_recorded_at,
        through_recorded_at: through_recorded_at
      )
    end.to raise_error(Platform::AuditEvidence::Application::Errors::StorageUnavailable)
  end

  it "rejects an integrity result containing mixed Organizations" do
    use_case = Platform::AuditEvidence::Application::BuildIntegrityManifest.new(
      reader: HostileOrganizationEventReader.new([
        organization_event(organization_id: organization_id, event_number: 20),
        organization_event(organization_id: other_organization_id, event_number: 30)
      ])
    )

    expect do
      use_case.call(
        authorization: access_authorization(:integrity_manifest),
        from_recorded_at: from_recorded_at,
        through_recorded_at: through_recorded_at
      )
    end.to raise_error(Platform::AuditEvidence::Application::Errors::StorageUnavailable)
  end

  def access_authorization(operation)
    Platform::AuditEvidence::Application::Contracts::AccessAuthorization.__send__(
      :issue,
      operation: operation,
      organization_reference: Platform::AuditEvidence::Domain::OrganizationReference.new(organization_id),
      actor_user_id: uuid(10),
      actor_session_id: uuid(11),
      authorization_reference: uuid(12),
      assurance_reference: uuid(13),
      authorized_at: Time.utc(2026, 12, 1, 10, 0, 0)
    )
  end

  def organization_event(organization_id:, event_number: 20)
    Platform::AuditEvidence::Application::Contracts::OrganizationEvent.new(
      **organization_event_attributes(organization_id: organization_id, event_number: event_number)
    )
  end

  def organization_event_attributes(organization_id:, event_number:)
    {
      event_id: uuid(event_number),
      organization_id: organization_id,
      registration_id: uuid(event_number + 1),
      producer_key: "workforce.employee_administration",
      event_type: "workforce.employee.created",
      event_version: 1,
      occurred_at: Time.utc(2026, 12, 1, 8, 10, 0),
      recorded_at: Time.utc(2026, 12, 1, 8, 10, 1),
      actor_user_id: uuid(10),
      actor_session_id: uuid(11),
      correlation_id: uuid(event_number + 2),
      causation_id: nil,
      target_type: "workforce.employee",
      target_id: uuid(event_number + 3),
      outcome: "succeeded",
      idempotency_key: "workforce.employee.create/#{uuid(event_number + 3)}",
      metadata: {
        "assurance_reference" => uuid(13),
        "role_assignment_reference" => uuid(event_number + 4)
      }
    }
  end

  def uuid(number)
    format("00000000-0000-4000-8000-%012d", number)
  end
end
