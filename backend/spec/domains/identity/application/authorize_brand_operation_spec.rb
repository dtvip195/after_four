require "rails_helper"

RSpec.describe Identity::Application::UseCases::AuthorizeBrandOperation do
  Authority = Struct.new(:evidence, :calls) do
    def initialize(evidence)
      super(evidence, [])
    end

    def resolve(**keywords)
      calls << keywords
      raise evidence if evidence.is_a?(Exception)

      evidence
    end
  end

  let(:user_id) { uuid(1) }
  let(:brand_id) { uuid(2) }
  let(:branch_id) { uuid(3) }
  let(:membership_id) { uuid(4) }
  let(:session_id) { uuid(5) }
  let(:evaluated_at) { Time.utc(2026, 12, 1, 10, 0, 0) }
  let(:capability) do
    Identity::Domain::ValueObjects::BrandCapability::WORKFORCE_EMPLOYEE_CREATE
  end
  let(:context) do
    actor = Identity::Application::Contracts::BrandAuthenticatedActor.new(
      user_id:,
      brand_id:,
      branch_id:,
      workforce_branch_membership_id: membership_id,
      session_id:,
      security_version: 7
    )
    Identity::Application::Contracts::TrustedAuthorizationContext
      .__send__(:issue_from_verified_actor, actor)
  end
  let(:request) do
    Identity::Application::Contracts::BrandAuthorizationRequest.new(
      context:,
      capability:,
      correlation_reference: safe_reference(10)
    )
  end
  let(:evidence) do
    { brand_id:, branch_id:, membership_id: }.freeze
  end
  let(:authority) { Authority.new(evidence) }
  let(:use_case) { described_class.new(authority:, clock: -> { evaluated_at }) }

  it "issues Brand authority from the selected Branch membership's explicit grant" do
    result = use_case.call(context:, request:)

    expect(result).to be_allowed
    expect(result.authorization).to have_attributes(
      user_id:,
      session_id:,
      brand_id:,
      capability:,
      membership_id: membership_id,
      assurance_reference: membership_id,
      evaluated_at:
    )
    expect(authority.calls).to contain_exactly(
      user_id:,
      session_id:,
      security_version: 7,
      brand_id:,
      membership_id:,
      branch_id:,
      capability_code: capability.value
    )
  end

  it "denies evidence from another Brand, Branch, or membership" do
    authority.evidence = evidence.merge(brand_id: uuid(20))
    expect(use_case.call(context:, request:)).to be_denied

    authority.evidence = evidence.merge(branch_id: uuid(21))
    expect(use_case.call(context:, request:)).to be_denied

    authority.evidence = evidence.merge(membership_id: uuid(22))
    expect(use_case.call(context:, request:)).to be_denied
  end

  it "denies an Owner-only context because Owner identity is not POS authority" do
    actor = Identity::Application::Contracts::AuthenticatedActor.new(
      user_id:,
      brand_id:,
      session_id:
    )
    owner_context = Identity::Application::Contracts::TrustedAuthorizationContext
      .__send__(:issue_from_verified_actor, actor)
    owner_request = Identity::Application::Contracts::BrandAuthorizationRequest.new(
      context: owner_context,
      capability:,
      correlation_reference: safe_reference(11)
    )

    expect(use_case.call(context: owner_context, request: owner_request)).to be_denied
    expect(authority.calls).to be_empty
  end

  it "converts dependency failures into the stable unexpected failure" do
    authority.evidence = RuntimeError.new("database detail")

    expect { use_case.call(context:, request:) }
      .to raise_error(Identity::Application::Errors::UnexpectedFailure)
  end

  def safe_reference(number)
    Identity::Application::Contracts::SafeFailureReference.new(uuid(number))
  end

  def uuid(number)
    format("00000000-0000-4000-8000-%012d", number)
  end
end
