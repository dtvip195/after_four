require "rails_helper"

RSpec.describe "Workforce invitation and recovery ingress", type: :request do
  let!(:brand) { create(:brand_record) }
  let!(:branch) { create(:branch_record, brand:) }
  let!(:owner) do
    Identity::Infrastructure::Persistence::OwnerIdentityRecord.create!(
      email: "workforce-ingress-owner-#{SecureRandom.hex(4)}@example.test",
      display_name: "Workforce ingress owner",
      owner_code: "workforce-ingress-owner-#{SecureRandom.hex(4)}",
      status: "active",
      activated_at: Time.current
    )
  end
  let!(:assignment) do
    Identity::Infrastructure::Persistence::OwnerBrandAssignmentRecord.create!(
      brand_id: brand.id,
      owner_identity_id: owner.id,
      status: "active",
      assigned_at: Time.current,
      assigned_by_type: "system_migration",
      assigned_by_id: SecureRandom.uuid
    )
  end
  let!(:permission_revision) do
    profile = AccessControl::Infrastructure::Persistence::PermissionProfileRecord.create!(
      brand_id: brand.id,
      name: "Workforce ingress profile #{SecureRandom.hex(4)}",
      description: "Real request ingress fixture",
      status: "active"
    )
    AccessControl::Infrastructure::Persistence::PermissionProfileRevisionRecord.create!(
      permission_profile: profile,
      brand_id: brand.id,
      version: 1,
      status: "published",
      created_by_owner_identity_id: owner.id,
      published_at: Time.current
    )
  end

  it "rejects both token-bearing flows before dispatch when the browser origin is not trusted" do
    post "/api/v1/workforce/invitations/acceptance",
      params: { token: "untrusted-invitation-token", password: "password" },
      headers: { "Origin" => "https://untrusted.example" },
      as: :json
    expect(response).to have_http_status(:unprocessable_content)
    expect(response.parsed_body.dig("error", "code")).to eq("invalid_request")

    post "/api/v1/workforce/recoveries",
      params: { token: "untrusted-recovery-token", password: "password" },
      headers: { "Origin" => "https://untrusted.example" },
      as: :json
    expect(response).to have_http_status(:unprocessable_content)
    expect(response.parsed_body.dig("error", "code")).to eq("invalid_request")
  end

  it "returns generic failures for invalid invitation and recovery credentials" do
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

  it "rejects expired invitations and consumes a valid invitation exactly once" do
    expired_token = "expired-invitation-#{SecureRandom.hex(4)}"
    expired = create_invitation(token: expired_token, expires_at: 1.minute.ago)

    post "/api/v1/workforce/invitations/acceptance",
      params: { token: expired_token, password: "Invitation password 123!", password_confirmation: "Invitation password 123!" },
      headers: { "Origin" => "http://localhost:5173" },
      as: :json
    expect(response).to have_http_status(:unprocessable_content)
    expect(response.parsed_body.dig("error", "code")).to eq("invitation_invalid")
    expect(expired.reload.status).to eq("pending")

    token = "valid-invitation-#{SecureRandom.hex(4)}"
    invitation = create_invitation(token:, expires_at: 1.hour.from_now)
    users_before = Identity::Infrastructure::Persistence::UserRecord.count
    post "/api/v1/workforce/invitations/acceptance",
      params: { token:, password: "Invitation password 123!", password_confirmation: "Invitation password 123!" },
      headers: { "Origin" => "http://localhost:5173" },
      as: :json
    expect(response).to have_http_status(:created), response.body
    expect(response.parsed_body.dig("data", "brand_id")).to eq(brand.id)
    expect(Identity::Infrastructure::Persistence::UserRecord.count).to eq(users_before + 1)
    expect(invitation.reload.status).to eq("accepted")

    expect do
      post "/api/v1/workforce/invitations/acceptance",
        params: { token:, password: "Invitation password 123!", password_confirmation: "Invitation password 123!" },
        headers: { "Origin" => "http://localhost:5173" },
        as: :json
    end.not_to change(Identity::Infrastructure::Persistence::UserRecord, :count)
    expect(response).to have_http_status(:unprocessable_content)
    expect(response.parsed_body.dig("error", "code")).to eq("invitation_invalid")
  end

  it "rejects expired recovery tokens and consumes a valid recovery token exactly once" do
    expired_user = create(:identity_user_record, brand_id: brand.id, username: "expired-recovery-user")
    expired_token, expired_digest = Devise.token_generator.generate(
      Identity::Infrastructure::Persistence::UserRecord, :reset_password_token
    )
    expired_user.update_columns(
      reset_password_token: expired_digest,
      reset_password_sent_at: 2.hours.ago,
      updated_at: Time.current
    )

    post "/api/v1/workforce/recoveries",
      params: { token: expired_token, password: "Recovery password 123!", password_confirmation: "Recovery password 123!" },
      headers: { "Origin" => "http://localhost:5173" },
      as: :json
    expect(response).to have_http_status(:unprocessable_content)
    expect(response.parsed_body.dig("error", "code")).to eq("recovery_invalid")

    user = create(:identity_user_record, brand_id: brand.id, username: "valid-recovery-user")
    token, digest = Devise.token_generator.generate(
      Identity::Infrastructure::Persistence::UserRecord, :reset_password_token
    )
    user.update_columns(
      reset_password_token: digest,
      reset_password_sent_at: Time.current,
      updated_at: Time.current
    )

    expect do
      post "/api/v1/workforce/recoveries",
        params: { token:, password: "Recovery password 123!", password_confirmation: "Recovery password 123!" },
        headers: { "Origin" => "http://localhost:5173" },
        as: :json
    end.to change { user.reload.encrypted_password }
    expect(response).to have_http_status(:ok), response.body
    expect(response.parsed_body.dig("data", "brand_id")).to eq(brand.id)
    expect(user.reload.reset_password_token).to be_nil

    expect do
      post "/api/v1/workforce/recoveries",
        params: { token:, password: "Recovery password 123!", password_confirmation: "Recovery password 123!" },
        headers: { "Origin" => "http://localhost:5173" },
        as: :json
    end.not_to change { user.reload.encrypted_password }
    expect(response).to have_http_status(:unprocessable_content)
    expect(response.parsed_body.dig("error", "code")).to eq("recovery_invalid")
  end

  private

  def create_invitation(token:, expires_at:)
    Workforce::Infrastructure::Persistence::AccessInvitationRecord.create!(
      brand_id: brand.id,
      branch_id: branch.id,
      invited_by_owner_brand_assignment_id: assignment.id,
      classification: "staff",
      permission_profile_revision_id: permission_revision.id,
      email: "invited-#{SecureRandom.hex(4)}@example.test",
      username: "invited-#{SecureRandom.hex(4)}",
      token_digest: Digest::SHA256.hexdigest(token),
      status: "pending",
      expires_at:
    )
  end
end
