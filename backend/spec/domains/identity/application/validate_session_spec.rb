require "rails_helper"

RSpec.describe Identity::Application::UseCases::ValidateSession do
  it "issues a trusted context only from a non-renewing verified-session result" do
    actor = Identity::Application::Contracts::AuthenticatedActor.new(
      user_id: SecureRandom.uuid,
      organization_id: SecureRandom.uuid,
      session_id: SecureRandom.uuid
    )
    session_store = instance_double(Identity::Application::Ports::SessionStore)
    allow(session_store).to receive(:validate).with(cookie_value: "opaque-token").and_return(actor)

    context = described_class.new(session_store:).call(cookie_value: "opaque-token")

    expect(context).to have_attributes(
      user_id: actor.user_id,
      organization_id: actor.organization_id,
      session_id: actor.session_id
    )
    expect(Identity::Application::Contracts::TrustedAuthorizationContext.trusted?(context)).to be(true)
  end

  it "fails closed when validation does not return an authenticated actor" do
    session_store = instance_double(Identity::Application::Ports::SessionStore)
    allow(session_store).to receive(:validate).and_return(nil)

    expect(described_class.new(session_store:).call(cookie_value: "invalid-token")).to be_nil
  end
end
