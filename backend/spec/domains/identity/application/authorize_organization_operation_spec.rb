require "rails_helper"

RSpec.describe Identity::Application::UseCases::AuthorizeOrganizationOperation do
  OrganizationAuthorizationReader = Struct.new(:result, :calls) do
    def initialize(result)
      super(result, [])
    end

    def call(**keywords)
      calls << keywords
      result
    end
  end

  let(:user_id) { uuid(1) }
  let(:session_id) { uuid(2) }
  let(:organization_id) { uuid(3) }
  let(:evaluated_at) { Time.utc(2026, 12, 1, 10, 0, 0) }
  let(:capability) do
    Identity::Domain::ValueObjects::OrganizationCapability::WORKFORCE_EMPLOYEE_CREATE
  end
  let(:context) do
    actor = Identity::Application::Contracts::AuthenticatedActor.new(
      user_id: user_id,
      organization_id: organization_id,
      session_id: session_id
    )
    Identity::Application::Contracts::TrustedAuthorizationContext
      .__send__(:issue_from_verified_actor, actor)
  end
  let(:request) do
    Identity::Application::Contracts::OrganizationAuthorizationRequest.new(
      context: context,
      capability: capability,
      correlation_reference: safe_reference(10)
    )
  end
  let(:role_reader) { OrganizationAuthorizationReader.new(owner_role_result) }
  let(:mfa_reader) { OrganizationAuthorizationReader.new(mfa_result) }
  let(:use_case) do
    described_class.new(
      role_assignment_reader: role_reader,
      session_mfa_assurance: mfa_reader,
      clock: -> { evaluated_at }
    )
  end

  it "issues sealed Organization authority only for an effective Owner with exact-action MFA" do
    result = use_case.call(context: context, request: request)

    expect(result).to be_allowed
    expect(Identity::Application::Contracts::OrganizationAuthorization.trusted?(result.authorization)).to be(true)
    expect(result.authorization).to have_attributes(
      user_id: user_id,
      session_id: session_id,
      organization_id: organization_id,
      capability: capability,
      evaluated_at: evaluated_at,
      correlation_reference: safe_reference(10),
      assurance_reference: safe_reference(11)
    )
    expect(role_reader.calls).to contain_exactly(include(branch_id: nil, organization_id: organization_id))
    expect(mfa_reader.calls).to contain_exactly(include(
      branch_id: nil,
      action_code: capability.value,
      organization_scoped: true,
      session_id: session_id
    ))
    expect { result.authorization.dup }.to raise_error(TypeError, /cannot be copied/)
    expect { result.authorization.clone(freeze: false) }.to raise_error(TypeError, /cannot be copied/)
  end

  it "denies same-Session MFA evidence bound to a different action" do
    mfa_reader.result = mfa_result(
      action_code: Identity::Domain::ValueObjects::OrganizationCapability::AUDIT_ORGANIZATION_READ.value
    )

    result = use_case.call(context: context, request: request)

    expect(result).to be_denied
    expect(result.reason).to eq(:assurance_insufficient)
    expect(result.authorization).to be_nil
  end

  it "denies same-Session MFA evidence bound to a different Organization" do
    mfa_reader.result = mfa_result(evidence_organization_id: uuid(21))

    result = use_case.call(context: context, request: request)

    expect(result).to be_denied
    expect(result.reason).to eq(:assurance_insufficient)
    expect(result.authorization).to be_nil
  end

  it "denies same-Session MFA evidence bound to a different user" do
    mfa_reader.result = mfa_result(evidence_user_id: uuid(22))

    result = use_case.call(context: context, request: request)

    expect(result).to be_denied
    expect(result.reason).to eq(:assurance_insufficient)
    expect(result.authorization).to be_nil
  end

  it "denies expired MFA evidence" do
    mfa_reader.result = mfa_result(
      verified_at: evaluated_at - 120,
      expires_at: evaluated_at
    )

    result = use_case.call(context: context, request: request)

    expect(result).to be_denied
    expect(result.reason).to eq(:assurance_insufficient)
    expect(result.authorization).to be_nil
  end

  it "denies invalidated MFA evidence" do
    mfa_reader.result = mfa_result(invalidated_at: evaluated_at - 1)

    result = use_case.call(context: context, request: request)

    expect(result).to be_denied
    expect(result.reason).to eq(:assurance_insufficient)
    expect(result.authorization).to be_nil
  end

  it "rejects MFA evidence with missing required claims" do
    attributes = {
      user_id: user_id,
      session_id: session_id,
      organization_id: organization_id,
      branch_id: nil,
      organization_scoped: true,
      verified_at: evaluated_at - 60,
      expires_at: evaluated_at + 60,
      invalidated_at: nil,
      assurance_reference: safe_reference(11)
    }

    expect do
      Identity::Application::Contracts::SessionMfaAssuranceEvidence.new(**attributes)
    end.to raise_error(ArgumentError, /action_code/)
  end

  it "denies Branch roles and absent or mismatched MFA without issuing authority" do
    role_reader.result = role_result(Identity::Domain::ValueObjects::RoleCode::BRANCH_MANAGER, branch_id: uuid(20))
    expect(use_case.call(context: context, request: request)).to be_denied

    role_reader.result = owner_role_result
    mfa_reader.result = Identity::Application::Ports::SessionMfaAssurance::Result.insufficient
    result = use_case.call(context: context, request: request)
    expect(result).to be_denied
    expect(result.reason).to eq(:assurance_insufficient)
    expect(result.authorization).to be_nil
  end

  it "fails closed for unavailable dependencies and untrusted request context" do
    role_reader.result = Identity::Application::Ports::RoleAssignmentReader::Result.unavailable(safe_reference(30))
    expect(use_case.call(context: context, request: request)).to be_dependency_unavailable

    plausible = Data.define(:user_id, :organization_id, :session_id).new(
      user_id: user_id,
      organization_id: organization_id,
      session_id: session_id
    )
    expect(use_case.call(context: plausible, request: request)).to be_denied
  end

  it "does not expose public constructors for authority or accept POS capabilities" do
    expect { Identity::Application::Contracts::OrganizationAuthorization.new }.to raise_error(NoMethodError)
    expect do
      Identity::Application::Contracts::OrganizationAuthorizationRequest.new(
        context: context,
        capability: Identity::Domain::ValueObjects::PosCapability::ORDERS_CREATE,
        correlation_reference: safe_reference(40)
      )
    end.to raise_error(ArgumentError, /OrganizationCapability/)
  end

  def owner_role_result
    role_result(Identity::Domain::ValueObjects::RoleCode::OWNER, branch_id: nil)
  end

  def role_result(role, branch_id:)
    assignment = Identity::Domain::Entities::RoleAssignment.new(
      id: uuid(4),
      user_id: user_id,
      organization_id: organization_id,
      branch_id: branch_id,
      role_code: role,
      effective_from: evaluated_at - 60,
      effective_until: evaluated_at + 60
    )
    evidence = Identity::Application::Contracts::RoleAssignmentEvidence.new(assignment: assignment)
    Identity::Application::Ports::RoleAssignmentReader::Result.found(evidence)
  end

  def mfa_result(
    evidence_user_id: user_id,
    evidence_session_id: session_id,
    evidence_organization_id: organization_id,
    branch_id: nil,
    action_code: capability.value,
    organization_scoped: true,
    verified_at: evaluated_at - 60,
    expires_at: evaluated_at + 60,
    invalidated_at: nil
  )
    evidence = Identity::Application::Contracts::SessionMfaAssuranceEvidence.new(
      user_id: evidence_user_id,
      session_id: evidence_session_id,
      organization_id: evidence_organization_id,
      branch_id: branch_id,
      action_code: action_code,
      organization_scoped: organization_scoped,
      verified_at: verified_at,
      expires_at: expires_at,
      invalidated_at: invalidated_at,
      assurance_reference: safe_reference(11)
    )
    Identity::Application::Ports::SessionMfaAssurance::Result.satisfied(evidence)
  end

  def safe_reference(number)
    Identity::Application::Contracts::SafeFailureReference.new(uuid(number))
  end

  def uuid(number)
    format("00000000-0000-4000-8000-%012d", number)
  end
end
