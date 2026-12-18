require "rails_helper"

RSpec.describe "Workforce invitation and recovery ingress", type: :request do
  let(:invitation_acceptance) { instance_double(Workforce::Application::UseCases::AcceptAccessInvitation) }
  let(:recovery) { instance_double(WorkforceAccountRecovery) }

  before do
    allow(WorkforceAccessInvitationComposition).to receive(:accept_use_case)
      .and_return(invitation_acceptance)
    allow(WorkforceAccountRecovery).to receive(:new).and_return(recovery)
    allow(invitation_acceptance).to receive(:call)
    allow(recovery).to receive(:call)
  end

  it "rejects both token-bearing flows before dispatch when the browser origin is not trusted" do
    post "/api/v1/workforce/invitations/acceptance",
      params: { token: "untrusted-invitation-token", password: "password" },
      headers: { "Origin" => "https://untrusted.example" },
      as: :json
    expect(response).to have_http_status(:unprocessable_content)
    expect(response.parsed_body.dig("error", "code")).to eq("invalid_request")
    expect(invitation_acceptance).not_to have_received(:call)

    post "/api/v1/workforce/recoveries",
      params: { token: "untrusted-recovery-token", password: "password" },
      headers: { "Origin" => "https://untrusted.example" },
      as: :json
    expect(response).to have_http_status(:unprocessable_content)
    expect(response.parsed_body.dig("error", "code")).to eq("invalid_request")
    expect(recovery).not_to have_received(:call)
  end

  it "returns generic Vietnamese failures without echoing invalid credentials" do
    allow(invitation_acceptance).to receive(:call)
      .and_return(Workforce::Application::AccessInvitationResult.failure("invitation_invalid"))
    allow(recovery).to receive(:call)
      .and_return(Workforce::Application::AccessInvitationResult.failure("recovery_invalid"))

    post "/api/v1/workforce/invitations/acceptance",
      params: {
        token: "invalid-invitation-token",
        password: "invalid-password",
        password_confirmation: "invalid-password"
      },
      headers: { "Origin" => "http://localhost:5173" },
      as: :json
    expect(response).to have_http_status(:unprocessable_content)
    expect(response.body).not_to include("invalid-invitation-token", "invalid-password")
    expect(response.headers.fetch("Cache-Control")).to include("no-store")

    post "/api/v1/workforce/recoveries",
      params: {
        token: "invalid-recovery-token",
        password: "invalid-password",
        password_confirmation: "invalid-password"
      },
      headers: { "Origin" => "http://localhost:5173" },
      as: :json
    expect(response).to have_http_status(:unprocessable_content)
    expect(response.body).not_to include("invalid-recovery-token", "invalid-password")
    expect(response.headers.fetch("Cache-Control")).to include("no-store")
  end
end
