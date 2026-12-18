require "rails_helper"
require "base64"
require "openssl"

RSpec.describe Platform::Notifications::Infrastructure::ResendWebhookVerifier do
  it "accepts a current signed event and rejects tampering" do
    secret_bytes = "w" * 32
    secret = "whsec_#{Base64.strict_encode64(secret_bytes)}"
    timestamp = Time.now.to_i.to_s
    event_id = "evt_test_123"
    payload = JSON.generate(
      type: "email.delivered",
      created_at: Time.now.utc.iso8601,
      data: { email_id: "provider-message-1" }
    )
    signed_content = "#{event_id}.#{timestamp}.#{payload}"
    signature = Base64.strict_encode64(OpenSSL::HMAC.digest("sha256", secret_bytes, signed_content))
    headers = {
      "svix-id" => event_id,
      "svix-timestamp" => timestamp,
      "svix-signature" => "v1,#{signature}"
    }
    verifier = described_class.new(secret: -> { secret })

    event = verifier.verify(payload:, headers:)
    expect(event).to have_attributes(
      provider: "resend",
      provider_event_id: event_id,
      provider_message_id: "provider-message-1",
      event_type: "email.delivered"
    )
    expect {
      verifier.verify(payload: payload.sub("delivered", "bounced"), headers:)
    }.to raise_error(Platform::Notifications::Application::Errors::InvalidWebhook)
  end

  it "rejects a correctly signed event whose SDK timestamp tolerance has expired" do
    secret_bytes = "w" * 32
    secret = "whsec_#{Base64.strict_encode64(secret_bytes)}"
    timestamp = 6.minutes.ago.to_i.to_s
    event_id = "evt_stale_123"
    payload = JSON.generate(
      type: "email.delivered",
      created_at: Time.now.utc.iso8601,
      data: { email_id: "provider-message-stale" }
    )
    signed_content = "#{event_id}.#{timestamp}.#{payload}"
    signature = Base64.strict_encode64(OpenSSL::HMAC.digest("sha256", secret_bytes, signed_content))
    headers = {
      "svix-id" => event_id,
      "svix-timestamp" => timestamp,
      "svix-signature" => "v1,#{signature}"
    }

    expect {
      described_class.new(secret: -> { secret }).verify(payload:, headers:)
    }.to raise_error(Platform::Notifications::Application::Errors::InvalidWebhook)
  end
end
