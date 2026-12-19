require "rails_helper"
require "base64"
require "openssl"

RSpec.describe "Resend webhook ingress", type: :request do
  let(:secret_bytes) { "w" * 32 }
  let(:secret) { "whsec_#{Base64.strict_encode64(secret_bytes)}" }

  around do |example|
    original = ENV["RESEND_WEBHOOK_SIGNING_SECRET"]
    ENV["RESEND_WEBHOOK_SIGNING_SECRET"] = secret
    example.run
  ensure
    ENV["RESEND_WEBHOOK_SIGNING_SECRET"] = original
  end

  it "accepts a current signed event, records it once, and rejects tampering" do
    payload = webhook_payload(email_id: "provider-message-request-1")
    headers = webhook_headers(payload:)

    before_count = Platform::Notifications::Infrastructure::Persistence::ProviderEventRecord.count
    post "/api/v1/webhooks/resend", params: payload, headers: headers
    expect(response).to have_http_status(:no_content), response.body
    expect(Platform::Notifications::Infrastructure::Persistence::ProviderEventRecord.count)
      .to eq(before_count + 1)
    expect(response.headers.fetch("Cache-Control")).to include("no-store")

    expect do
      post "/api/v1/webhooks/resend", params: payload, headers: headers
    end.not_to change(Platform::Notifications::Infrastructure::Persistence::ProviderEventRecord, :count)
    expect(response).to have_http_status(:no_content)

    tampered = payload.sub("provider-message-request-1", "provider-message-request-tampered")
    post "/api/v1/webhooks/resend", params: tampered, headers: headers
    expect(response).to have_http_status(:unauthorized)
  end

  it "rejects a correctly signed webhook whose timestamp tolerance has expired" do
    payload = webhook_payload(email_id: "provider-message-request-stale")
    headers = webhook_headers(payload:, timestamp: 6.minutes.ago.to_i.to_s)

    post "/api/v1/webhooks/resend", params: payload, headers: headers
    expect(response).to have_http_status(:unauthorized)
    expect(response.headers.fetch("Cache-Control")).to include("no-store")
  end

  private

  def webhook_payload(email_id:)
    JSON.generate(
      type: "email.delivered",
      created_at: Time.current.utc.iso8601,
      data: { email_id: }
    )
  end

  def webhook_headers(payload:, timestamp: Time.current.to_i.to_s)
    event_id = "evt_request_#{SecureRandom.hex(6)}"
    signed_content = "#{event_id}.#{timestamp}.#{payload}"
    signature = Base64.strict_encode64(
      OpenSSL::HMAC.digest("sha256", secret_bytes, signed_content)
    )
    {
      "CONTENT_TYPE" => "application/json",
      "svix-id" => event_id,
      "svix-timestamp" => timestamp,
      "svix-signature" => "v1,#{signature}"
    }
  end
end
