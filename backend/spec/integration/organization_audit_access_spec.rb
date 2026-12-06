require "rails_helper"

RSpec.describe "Organization audit access" do
  self.use_transactional_tests = false

  let(:reader) { Platform::AuditEvidence::Infrastructure::PostgresqlEventReader.new }

  before do
    @organization = create(:organization_record, name: "Audit Access Organization")
    @other_organization = create(:organization_record, name: "Other Audit Access Organization")
    @employee_ids = [ SecureRandom.uuid, SecureRandom.uuid ]
    @employee_ids.each_with_index do |employee_id, index|
      CreateAuditedEmployee.new.call(
        identity_authorization: identity_authorization(
          Identity::Domain::ValueObjects::OrganizationCapability::WORKFORCE_EMPLOYEE_CREATE,
          organization: @organization,
          correlation: uuid(10 + index),
          evaluated_at: Time.utc(2026, 12, 1, 14, index, 0)
        ),
        employee_id: employee_id
      )
    end
  end

  after do
    connection = ActiveRecord::Base.connection
    connection.execute(
      "ALTER TABLE organization_audit_events DISABLE TRIGGER organization_audit_events_reject_update_delete"
    )
    ids = [ @organization.id, @other_organization.id ]
    Platform::AuditEvidence::Infrastructure::Persistence::OrganizationEventRecord
      .where(organization_id: ids).delete_all
    connection.execute(
      "ALTER TABLE organization_audit_events ENABLE TRIGGER organization_audit_events_reject_update_delete"
    )
    Workforce::Infrastructure::Persistence::EmployeeRecord.where(organization_id: ids).delete_all
    connection.execute("ALTER TABLE public.organizations DISABLE TRIGGER ALL")
    ActiveRecord::Base.transaction do
      Organization::Infrastructure::Persistence::OrganizationRecord.where(id: ids).delete_all
      Organization::Infrastructure::Persistence::BrandRecord.where(
        id: [ @organization.brand_id, @other_organization.brand_id ]
      ).delete_all
    end
    connection.execute("ALTER TABLE public.organizations ENABLE TRIGGER ALL")
  end

  it "reads only the authorized Organization with stable keyset pagination" do
    authorization = access_authorization(:read)
    first = AuditEvidenceComposition.read_use_case(reader: reader).call(
      authorization: authorization,
      limit: 1
    )
    second = AuditEvidenceComposition.read_use_case(reader: reader).call(
      authorization: authorization,
      cursor: first.next_cursor,
      limit: 1
    )

    expect(first.events.length).to eq(1)
    expect(first.next_cursor).not_to be_nil
    expect(second.events.length).to eq(1)
    expect(second.next_cursor).to be_nil
    expect((first.events + second.events).map { |event| event.target_id.to_s }.sort)
      .to eq(@employee_ids.sort)
    expect((first.events + second.events).map(&:organization_reference).uniq)
      .to eq([ authorization.organization_reference ])
  end

  it "builds bounded deterministic exports and comparable integrity manifests" do
    events = Platform::AuditEvidence::Infrastructure::Persistence::OrganizationEventRecord.where(
      organization_id: @organization.id
    )
    from = events.minimum(:recorded_at).to_time.utc - 1
    through = events.maximum(:recorded_at).to_time.utc + 1
    export = AuditEvidenceComposition.export_use_case(reader: reader).call(
      authorization: access_authorization(:export),
      from_recorded_at: from,
      through_recorded_at: through
    )
    manifest = AuditEvidenceComposition.integrity_manifest_use_case(reader: reader).call(
      authorization: access_authorization(:integrity_manifest),
      from_recorded_at: from,
      through_recorded_at: through
    )

    expect(export.event_count).to eq(2)
    expect(export.sha256).to eq(manifest.sha256)
    expect(export.jsonl.lines.length).to eq(2)
    expect(export.jsonl).to include(@organization.id)
    expect(manifest.event_count).to eq(2)
    expect(manifest.first_event_id).not_to be_nil
    expect(manifest.last_event_id).not_to be_nil
  end

  it "fails closed for wrong capabilities, fabricated contracts, and oversized ranges" do
    wrong = identity_authorization(
      Identity::Domain::ValueObjects::OrganizationCapability::AUDIT_ORGANIZATION_EXPORT,
      organization: @organization,
      correlation: uuid(40),
      evaluated_at: Time.utc(2026, 12, 1, 15, 0, 0)
    )
    expect do
      AuditAccessAuthorizationAdapter.new.call(identity_authorization: wrong, operation: :read)
    end.to raise_error(Platform::AuditEvidence::Application::Errors::AccessDenied)
    expect do
      AuditEvidenceComposition.read_use_case(reader: reader).call(authorization: Object.new)
    end.to raise_error(Platform::AuditEvidence::Application::Errors::AccessDenied)
    copy_source = identity_authorization(
      Identity::Domain::ValueObjects::OrganizationCapability::AUDIT_ORGANIZATION_READ,
      organization: @organization,
      correlation: uuid(41),
      evaluated_at: Time.utc(2026, 12, 1, 15, 1, 0)
    )
    expect do
      forged = copy_source.dup
      forged.instance_variable_set(:@organization_id, @other_organization.id)
      AuditAccessAuthorizationAdapter.new.call(identity_authorization: forged, operation: :read)
    end.to raise_error(TypeError, /cannot be copied/)

    events = Platform::AuditEvidence::Infrastructure::Persistence::OrganizationEventRecord.where(
      organization_id: @organization.id
    )
    expect do
      AuditEvidenceComposition.export_use_case(reader: reader).call(
        authorization: access_authorization(:export),
        from_recorded_at: events.minimum(:recorded_at).to_time.utc - 1,
        through_recorded_at: events.maximum(:recorded_at).to_time.utc + 1,
        maximum_events: 1
      )
    end.to raise_error(Platform::AuditEvidence::Application::Errors::ExportTooLarge)
  end

  it "returns no evidence for a different authorized Organization" do
    authorization = access_authorization(:read, organization: @other_organization)
    page = AuditEvidenceComposition.read_use_case(reader: reader).call(authorization: authorization)

    expect(page.events).to be_empty
    expect(page.next_cursor).to be_nil
  end

  it "keeps translated Audit access authority non-copyable" do
    authorization = access_authorization(:read)

    expect { authorization.dup }.to raise_error(TypeError, /cannot be copied/)
    expect { authorization.clone(freeze: false) }.to raise_error(TypeError, /cannot be copied/)
  end

  def access_authorization(operation, organization: @organization)
    capability = AuditAccessAuthorizationAdapter::CAPABILITIES.fetch(operation)
    identity = identity_authorization(
      capability,
      organization: organization,
      correlation: SecureRandom.uuid,
      evaluated_at: Time.utc(2026, 12, 1, 16, 0, 0)
    )
    AuditAccessAuthorizationAdapter.new.call(
      identity_authorization: identity,
      operation: operation
    )
  end

  def identity_authorization(capability, organization:, correlation:, evaluated_at:)
    Identity::Application::Contracts::OrganizationAuthorization.__send__(
      :issue,
      user_id: uuid(1),
      session_id: uuid(2),
      organization_id: organization.id,
      capability: capability,
      role_assignment_id: uuid(3),
      evaluated_at: evaluated_at,
      assurance_reference: safe_reference(4),
      correlation_reference: Identity::Application::Contracts::SafeFailureReference.new(correlation)
    )
  end

  def safe_reference(number)
    Identity::Application::Contracts::SafeFailureReference.new(uuid(number))
  end

  def uuid(number)
    format("00000000-0000-4000-8000-%012d", number)
  end
end
