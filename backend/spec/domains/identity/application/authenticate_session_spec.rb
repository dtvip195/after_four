require "rails_helper"

RSpec.describe Identity::Application::UseCases::AuthenticateSession do
  let(:actor) do
    Identity::Application::Contracts::AuthenticatedActor.new(
      user_id: SecureRandom.uuid,
      organization_id: SecureRandom.uuid,
      session_id: SecureRandom.uuid
    )
  end

  it "issues a trusted context only from the configured verified-session port" do
    session_store = instance_double(Identity::Application::Ports::SessionStore)
    allow(session_store).to receive(:authenticate).and_return(actor)

    context = described_class.new(session_store: session_store).call(cookie_value: "opaque-cookie")

    expect(context).to have_attributes(
      user_id: actor.user_id,
      organization_id: actor.organization_id,
      session_id: actor.session_id
    )
    expect(Identity::Application::Contracts::TrustedAuthorizationContext.trusted?(context)).to be(true)
    expect { context.dup }.to raise_error(TypeError, /cannot be copied/)
    expect { context.clone(freeze: false) }.to raise_error(TypeError, /cannot be copied/)

    issued_claims = {
      user_id: context.user_id.dup,
      organization_id: context.organization_id.dup,
      session_id: context.session_id.dup
    }
    actor.user_id.replace(SecureRandom.uuid)
    actor.organization_id.replace(SecureRandom.uuid)
    actor.session_id.replace(SecureRandom.uuid)
    retained_claims = {
      user_id: context.user_id,
      organization_id: context.organization_id,
      session_id: context.session_id
    }
    expect(retained_claims).to eq(issued_claims)
    expect(retained_claims.values).to all(be_frozen)
    expect(Identity::Application::Contracts::TrustedAuthorizationContext.trusted?(context)).to be(true)
  end

  it "does not expose ordinary construction and rejects a non-actor session result" do
    context_class = Identity::Application::Contracts::TrustedAuthorizationContext
    session_store = instance_double(Identity::Application::Ports::SessionStore)
    allow(session_store).to receive(:authenticate).and_return(
      { user_id: actor.user_id, organization_id: actor.organization_id, session_id: actor.session_id }
    )

    expect { context_class.new }.to raise_error(NoMethodError)
    expect(described_class.new(session_store: session_store).call(cookie_value: "opaque-cookie")).to be_nil

    allow(session_store).to receive(:authenticate).and_return(
      Identity::Application::Contracts::AuthenticatedActor.new(
        user_id: "not-a-uuid",
        organization_id: actor.organization_id,
        session_id: actor.session_id
      )
    )
    expect(described_class.new(session_store: session_store).call(cookie_value: "opaque-cookie")).to be_nil
  end
end
