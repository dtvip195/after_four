require "rails_helper"

RSpec.describe "Disposable Platform Root E2E proof endpoint", type: :request do
  around do |example|
    previous_token = ENV["AFTER_FOUR_E2E_PROOF_TOKEN"]
    previous_key = ENV["PLATFORM_ROOT_INGRESS_SIGNING_KEY"]
    ENV["AFTER_FOUR_E2E_PROOF_TOKEN"] = "disposable-e2e-proof-token"
    ENV["PLATFORM_ROOT_INGRESS_SIGNING_KEY"] = "disposable-e2e-signing-key-32-bytes-minimum"
    example.run
  ensure
    ENV["AFTER_FOUR_E2E_PROOF_TOKEN"] = previous_token
    ENV["PLATFORM_ROOT_INGRESS_SIGNING_KEY"] = previous_key
  end

  it "signs only a loopback test request and never returns the signing key" do
    post "/api/v1/__test__/platform-root/device-proof",
      params: {
        method: "GET",
        path: "/api/v1/platform/administration/overview",
        device_identity: "disposable-managed-device-identity"
      },
      headers: {
        "X-After-Four-E2E-Token" => "disposable-e2e-proof-token",
        "REMOTE_ADDR" => "127.0.0.1"
      },
      as: :json

    expect(response).to have_http_status(:ok)
    expect(response.headers.fetch("Cache-Control")).to include("no-store")
    expect(response.parsed_body.keys).to contain_exactly("timestamp", "nonce", "proof", "plane")
    expect(response.body).not_to include("disposable-e2e-signing-key-32-bytes-minimum")
  end

  it "fails closed without the disposable token" do
    post "/api/v1/__test__/platform-root/device-proof",
      params: { method: "GET", path: "/api/v1/platform/root/session", device_identity: "disposable" },
      headers: { "REMOTE_ADDR" => "127.0.0.1" },
      as: :json

    expect(response).to have_http_status(:not_found)
  end
end
