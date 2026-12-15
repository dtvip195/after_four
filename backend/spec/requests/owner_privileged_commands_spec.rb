require "rails_helper"
require "webauthn/fake_client"

RSpec.describe "Owner privileged command authorization", type: :request do
  let(:organization) { create(:organization_record) }
  let(:brand) { organization.owning_brand }
  let(:branch) { create(:branch_record, brand:, organization:) }
  let(:owner) do
    Identity::Infrastructure::Persistence::OwnerIdentityRecord.create!(
      email: "privileged-owner@example.test",
      display_name: "Privileged Owner",
      webauthn_user_handle: WebAuthn.generate_user_id,
      status: "active",
      activated_at: Time.current
    )
  end
  let!(:membership) do
    Identity::Infrastructure::Persistence::BrandOwnerMembershipRecord.create!(
      brand_id: brand.id,
      owner_identity_id: owner.id,
      status: "active",
      generation: 1,
      effective_from: Time.current,
      governance_policy_version: "qualified-majority-v2",
      transition_actor_type: "platform_root",
      transition_actor_id: SecureRandom.uuid
    )
  end
  let(:client) do
    WebAuthn::FakeClient.new(
      "http://localhost:5173",
      authenticator: WebAuthn::FakeAuthenticator.new
    )
  end
  let!(:credential) { create_real_credential }
  let(:session_secret) { SecureRandom.urlsafe_base64(32) }
  let(:csrf_token) { SecureRandom.urlsafe_base64(32) }
  let!(:session) do
    Identity::Infrastructure::Persistence::OwnerAuthenticationSessionRecord.create!(
      owner_identity_id: owner.id,
      authenticated_credential_id: credential.id,
      secret_verifier_digest: Digest::SHA256.hexdigest(session_secret),
      csrf_verifier_digest: Digest::SHA256.hexdigest(csrf_token),
      authenticated_at: Time.current,
      last_seen_at: Time.current,
      idle_expires_at: 15.minutes.from_now,
      absolute_expires_at: 8.hours.from_now,
      security_version: owner.security_version
    )
  end

  around do |example|
    original_key = ENV["AFTER_FOUR_BANK_BENEFICIARY_ENCRYPTION_KEY"]
    ENV["AFTER_FOUR_BANK_BENEFICIARY_ENCRYPTION_KEY"] = Base64.strict_encode64("b" * 32)
    example.run
  ensure
    ENV["AFTER_FOUR_BANK_BENEFICIARY_ENCRYPTION_KEY"] = original_key
  end

  it "binds a bank configuration assertion to the exact payload and consumes it once" do
    input = {
      "brand_id" => brand.id,
      "organization_id" => organization.id,
      "branch_id" => branch.id,
      "bank_name" => "Disposable Test Bank",
      "account_holder" => "DISPOSABLE BENEFICIARY",
      "account_number" => "000011112222",
      "qr_payload" => nil
    }
    intent = command_intent(input)
    ceremony_id = complete_step_up(intent:)
    changed = input.merge("account_number" => "999988887777")

    expect do
      post "/api/v1/owner/administration/bank-beneficiary-configurations",
        params: changed,
        headers: owner_headers,
        as: :json
    end.not_to change(
      Payments::Infrastructure::Persistence::BankTransferBeneficiaryConfigurationRecord,
      :count
    )
    expect(response).to have_http_status(:forbidden), response.body
    expect(response.parsed_body.dig("error", "code")).to eq("reauthentication_required")

    expect do
      post "/api/v1/owner/administration/bank-beneficiary-configurations",
        params: input,
        headers: owner_headers,
        as: :json
    end.to change(
      Payments::Infrastructure::Persistence::BankTransferBeneficiaryConfigurationRecord,
      :count
    ).by(1)
    expect(response).to have_http_status(:created), response.body
    expect(response.body).to include("••••2222")
    expect(response.body).not_to include("000011112222")

    ceremony = Identity::Infrastructure::Persistence::OwnerWebauthnCeremonyRecord.find(ceremony_id)
    expect(ceremony).to have_attributes(
      outcome: "succeeded",
      command_intent_digest: Identity::Application::Contracts::BusinessActionIntent.new(
        resource_type: intent.fetch("resource_type"),
        resource_reference: intent.fetch("resource_reference"),
        approval_decision: intent.fetch("approval_decision"),
        attributes: intent.fetch("attributes")
      ).digest
    )
    expect(ceremony.assurance_consumed_at).to be_present
    expect(ceremony.assurance_consumption_reference).to be_present
    expect do
      ApplicationRecord.transaction(requires_new: true) do
        ceremony.update_columns(
          command_intent_digest: "0" * 64,
          updated_at: ceremony.updated_at + 0.000001
        )
      end
    end.to raise_error(ActiveRecord::StatementInvalid, /Owner command intent is immutable/)
    expect do
      ApplicationRecord.transaction(requires_new: true) do
        ceremony.update_columns(
          assurance_consumed_at: nil,
          assurance_consumption_reference: nil,
          updated_at: ceremony.updated_at + 0.000001
        )
      end
    end.to raise_error(ActiveRecord::StatementInvalid, /consumed Owner assurance is immutable/)

    expect do
      post "/api/v1/owner/administration/bank-beneficiary-configurations",
        params: input,
        headers: owner_headers,
        as: :json
    end.not_to change(
      Payments::Infrastructure::Persistence::BankTransferBeneficiaryConfigurationRecord,
      :count
    )
    expect(response).to have_http_status(:forbidden), response.body
  end

  it "rejects malformed Owner command intents before invoking WebAuthn" do
    initial_count = Identity::Infrastructure::Persistence::OwnerWebauthnCeremonyRecord.count

    post "/api/v1/owner/step-up/options",
      params: {
        action_code: "platform.owner.bank_beneficiary.configure",
        target_id: branch.id,
        intent: {
          resource_type: "bank_beneficiary_configuration",
          resource_reference: branch.id,
          approval_decision: "configure",
          attributes: "not-an-object"
        }
      },
      headers: owner_headers,
      as: :json

    expect(response).to have_http_status(:unprocessable_content), response.body
    expect(response.parsed_body.dig("error", "code")).to eq("invalid_action_intent")
    expect(Identity::Infrastructure::Persistence::OwnerWebauthnCeremonyRecord.count)
      .to eq(initial_count)
  end

  it "requires and consumes exact Owner step-up before issuing workforce recovery" do
    workforce_user = create(
      :identity_user_record,
      organization_id: organization.id,
      username: "privileged-recovery-target",
      email: "privileged-recovery-target@example.test"
    )
    input = {
      "brand_id" => brand.id,
      "user_id" => workforce_user.id,
      "reason" => "Owner-approved account recovery"
    }
    intent = {
      "resource_type" => "workforce_account_recovery",
      "resource_reference" => workforce_user.id,
      "approval_decision" => "issue",
      "attributes" => input
    }
    path = "/api/v1/owner/administration/workforce/#{workforce_user.id}/recovery"

    expect do
      post path, params: input.except("user_id"), headers: owner_headers, as: :json
    end.not_to change { workforce_user.reload.reset_password_sent_at }
    expect(response).to have_http_status(:forbidden), response.body
    expect(response.parsed_body.dig("error", "code")).to eq("reauthentication_required")

    ceremony_id = complete_step_up(
      action_code: "platform.owner.workforce.recovery.issue",
      target_id: workforce_user.id,
      intent:
    )

    expect do
      post path, params: input.except("user_id"), headers: owner_headers, as: :json
    end.to change { workforce_user.reload.reset_password_sent_at }.from(nil)
    expect(response).to have_http_status(:created), response.body
    expect(response.parsed_body.dig("data", "delivery_token")).to be_present
    ceremony = Identity::Infrastructure::Persistence::OwnerWebauthnCeremonyRecord.find(ceremony_id)
    expect(ceremony.assurance_consumed_at).to be_present
    expect(Identity::Infrastructure::Persistence::BusinessAuthenticationEventRecord.where(
      user_id: workforce_user.id,
      action: "identity.business.webauthn.recovery_authority.consumed",
      target_type: "workforce_user",
      target_reference: workforce_user.id,
      outcome: "consumed"
    )).to exist

    issued_at = workforce_user.reload.reset_password_sent_at
    expect do
      post path, params: input.except("user_id"), headers: owner_headers, as: :json
    end.not_to change { workforce_user.reload.reset_password_sent_at }
    expect(response).to have_http_status(:forbidden), response.body
    expect(workforce_user.reset_password_sent_at).to eq(issued_at)
  end

  private

  def command_intent(attributes)
    {
      "resource_type" => "bank_beneficiary_configuration",
      "resource_reference" => branch.id,
      "approval_decision" => "configure",
      "attributes" => attributes
    }
  end

  def complete_step_up(
    intent:,
    action_code: "platform.owner.bank_beneficiary.configure",
    target_id: branch.id
  )
    post "/api/v1/owner/step-up/options",
      params: {
        action_code:,
        target_id:,
        intent:
      },
      headers: owner_headers,
      as: :json
    expect(response).to have_http_status(:ok), response.body
    options = response.parsed_body
    assertion = client.get(
      challenge: options.fetch("public_key").fetch("challenge"),
      user_verified: true
    )

    post "/api/v1/owner/step-up/verification",
      params: {
        action_code:,
        ceremony_id: options.fetch("ceremony_id"),
        credential: assertion,
        target_id:,
        intent:
      },
      headers: owner_headers,
      as: :json
    expect(response).to have_http_status(:ok), response.body
    options.fetch("ceremony_id")
  end

  def create_real_credential
    options = WebAuthn::Credential.options_for_create(
      user: {
        id: owner.webauthn_user_handle,
        name: owner.email,
        display_name: owner.display_name
      },
      authenticator_selection: { user_verification: "required" }
    )
    created = client.create(challenge: options.challenge, user_verified: true)
    verified = WebAuthn::Credential.from_create(created)
    verified.verify(options.challenge, user_verification: true)
    Identity::Infrastructure::Persistence::OwnerWebauthnCredentialRecord.create!(
      owner_identity_id: owner.id,
      credential_id: verified.id,
      public_key: verified.public_key,
      sign_count: verified.sign_count,
      nickname: "Owner command passkey",
      transports: [],
      backup_eligible: verified.backup_eligible? == true,
      backed_up: verified.backed_up? == true
    )
  end

  def owner_headers
    {
      "Origin" => "http://localhost:5173",
      "Cookie" => "#{Rails.configuration.x.platform_auth.owner_session_cookie_name}=" \
        "#{session.id}.#{session_secret}",
      "X-Owner-CSRF-Token" => csrf_token
    }
  end
end
