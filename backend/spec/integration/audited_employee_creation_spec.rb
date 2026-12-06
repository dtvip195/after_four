require "rails_helper"

RSpec.describe "Audited Workforce Employee creation" do
  self.use_transactional_tests = false

  before do
    @organization = create(:organization_record, name: "Audited Employee Organization")
  end

  after do
    connection = ActiveRecord::Base.connection
    connection.execute(
      "ALTER TABLE organization_audit_events DISABLE TRIGGER organization_audit_events_reject_update_delete"
    )
    Platform::AuditEvidence::Infrastructure::Persistence::OrganizationEventRecord
      .where(organization_id: @organization.id).delete_all
    connection.execute(
      "ALTER TABLE organization_audit_events ENABLE TRIGGER organization_audit_events_reject_update_delete"
    )
    Workforce::Infrastructure::Persistence::EmployeeRecord.where(organization_id: @organization.id).delete_all
    connection.execute("ALTER TABLE public.organizations DISABLE TRIGGER ALL")
    ActiveRecord::Base.transaction do
      Organization::Infrastructure::Persistence::OrganizationRecord.where(id: @organization.id).delete_all
      Organization::Infrastructure::Persistence::BrandRecord.where(id: @organization.brand_id).delete_all
    end
    connection.execute("ALTER TABLE public.organizations ENABLE TRIGGER ALL")
  end

  it "commits Employee state and trusted human evidence atomically and replays exactly" do
    employee_id = SecureRandom.uuid
    authorization = identity_authorization(
      Identity::Domain::ValueObjects::OrganizationCapability::WORKFORCE_EMPLOYEE_CREATE,
      correlation: uuid(10),
      evaluated_at: Time.utc(2026, 12, 1, 11, 0, 0)
    )
    use_case = CreateAuditedEmployee.new

    first = use_case.call(identity_authorization: authorization, employee_id: employee_id)
    replay = use_case.call(identity_authorization: authorization, employee_id: employee_id)
    event = Platform::AuditEvidence::Infrastructure::Persistence::OrganizationEventRecord.find(
      first.audit_receipt.event_id
    )

    expect(first.replayed).to be(false)
    expect(first.audit_receipt.disposition).to eq(:inserted_in_current_transaction)
    expect(replay.replayed).to be(true)
    expect(replay.audit_receipt.disposition).to eq(:matched_existing_in_current_snapshot)
    expect(replay.audit_receipt.event_id).to eq(first.audit_receipt.event_id)
    expect(event).to have_attributes(
      organization_id: @organization.id,
      producer_key: "workforce.employee_administration",
      event_type: "workforce.employee.created",
      actor_user_id: authorization.user_id,
      actor_session_id: authorization.session_id,
      target_type: "workforce.employee",
      target_id: employee_id,
      correlation_id: authorization.correlation_reference.to_s,
      outcome: "succeeded"
    )
    expect(event.metadata).to eq(
      "assurance_reference" => authorization.assurance_reference.to_s,
      "role_assignment_reference" => authorization.role_assignment_id
    )
    expect(event).not_to respond_to(:branch_id)
    expect(Workforce::Infrastructure::Persistence::EmployeeRecord.where(id: employee_id).count).to eq(1)
  end

  it "rolls Employee creation back when event registration is unavailable" do
    registry = Class.new do
      include Platform::AuditEvidence::Application::Ports::RegistrationRegistry

      def fetch(_operation) = nil
    end.new
    employee_id = SecureRandom.uuid
    use_case = CreateAuditedEmployee.new(registration_registry: registry)

    expect do
      use_case.call(
        identity_authorization: identity_authorization(
          Identity::Domain::ValueObjects::OrganizationCapability::WORKFORCE_EMPLOYEE_CREATE,
          correlation: uuid(20),
          evaluated_at: Time.utc(2026, 12, 1, 12, 0, 0)
        ),
        employee_id: employee_id
      )
    end.to raise_error(Platform::AuditEvidence::Application::Errors::EventNotApproved)
    expect(Workforce::Infrastructure::Persistence::EmployeeRecord.where(id: employee_id)).to be_empty
    expect(
      Platform::AuditEvidence::Infrastructure::Persistence::OrganizationEventRecord.where(
        organization_id: @organization.id
      )
    ).to be_empty
  end

  it "rejects a conflicting replay without creating duplicate evidence" do
    employee_id = SecureRandom.uuid
    use_case = CreateAuditedEmployee.new
    first = identity_authorization(
      Identity::Domain::ValueObjects::OrganizationCapability::WORKFORCE_EMPLOYEE_CREATE,
      correlation: uuid(30),
      evaluated_at: Time.utc(2026, 12, 1, 13, 0, 0)
    )
    use_case.call(identity_authorization: first, employee_id: employee_id)

    expect do
      use_case.call(
        identity_authorization: identity_authorization(
          Identity::Domain::ValueObjects::OrganizationCapability::WORKFORCE_EMPLOYEE_CREATE,
          correlation: uuid(31),
          evaluated_at: Time.utc(2026, 12, 1, 13, 1, 0)
        ),
        employee_id: employee_id
      )
    end.to raise_error(Platform::AuditEvidence::Application::Errors::ConflictingReplay)
    expect(Workforce::Infrastructure::Persistence::EmployeeRecord.where(id: employee_id).count).to eq(1)
    expect(
      Platform::AuditEvidence::Infrastructure::Persistence::OrganizationEventRecord.where(
        organization_id: @organization.id
      ).count
    ).to eq(1)
  end

  def identity_authorization(capability, correlation:, evaluated_at:)
    Identity::Application::Contracts::OrganizationAuthorization.__send__(
      :issue,
      user_id: uuid(1),
      session_id: uuid(2),
      organization_id: @organization.id,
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
