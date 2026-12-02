require "rails_helper"

RSpec.describe WorkforceAdministrationAuthorizationAdapter do
  let(:capability) do
    Identity::Domain::ValueObjects::OrganizationCapability::WORKFORCE_ASSIGNMENT_CREATE
  end
  let(:identity_authorization) do
    Identity::Application::Contracts::OrganizationAuthorization.__send__(
      :issue,
      user_id: uuid(1),
      session_id: uuid(2),
      organization_id: uuid(3),
      capability: capability,
      role_assignment_id: uuid(4),
      evaluated_at: Time.utc(2026, 12, 1, 10, 0, 0),
      assurance_reference: safe_reference(5),
      correlation_reference: safe_reference(6)
    )
  end

  it "translates sealed Identity evidence into an operation-specific Workforce contract" do
    authorization = described_class.new.call(
      identity_authorization: identity_authorization,
      operation: :assignment_create
    )

    expect(
      Workforce::Application::Contracts::AdministrationAuthorization.trusted?(
        authorization,
        operation: :assignment_create
      )
    ).to be(true)
    expect(authorization.organization_reference.to_s).to eq(uuid(3))
    expect(authorization.approving_actor_reference.to_s).to eq(uuid(1))
    expect(authorization.session_reference).to eq(uuid(2))
    expect(authorization.owner_approval_reference.to_s).to eq(uuid(6))
    expect(authorization.assurance_reference).to eq(uuid(5))
    expect(authorization.role_assignment_reference).to eq(uuid(4))
    expect { authorization.dup }.to raise_error(TypeError, /cannot be copied/)
    expect { authorization.clone(freeze: false) }.to raise_error(TypeError, /cannot be copied/)
  end

  it "rejects unsealed, wrong-capability, and unknown-operation inputs" do
    expect do
      described_class.new.call(identity_authorization: Object.new, operation: :assignment_create)
    end.to raise_error(Workforce::Application::Errors::UnauthorizedAdministration)

    expect do
      described_class.new.call(identity_authorization: identity_authorization, operation: :assignment_terminate)
    end.to raise_error(Workforce::Application::Errors::UnauthorizedAdministration)

    expect do
      described_class.new.call(identity_authorization: identity_authorization, operation: :invented)
    end.to raise_error(Workforce::Application::Errors::UnauthorizedAdministration)
  end

  it "rejects copy-based scope forgery before adapter translation" do
    expect do
      forged = identity_authorization.dup
      forged.instance_variable_set(:@organization_id, uuid(99))
      described_class.new.call(identity_authorization: forged, operation: :assignment_create)
    end.to raise_error(TypeError, /cannot be copied/)
  end

  def safe_reference(number)
    Identity::Application::Contracts::SafeFailureReference.new(uuid(number))
  end

  def uuid(number)
    format("00000000-0000-4000-8000-%012d", number)
  end
end
