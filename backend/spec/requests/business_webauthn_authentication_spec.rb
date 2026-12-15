require "rails_helper"
require "webauthn/fake_client"

RSpec.describe "Business WebAuthn authentication", type: :request do
  let(:organization) { create(:organization_record) }
  let(:brand) { create(:brand_record, organization: organization) }
  let(:branch) { create(:branch_record, brand: brand, organization: organization) }
  let(:approver) { create(:identity_user_record, organization_id: organization.id) }
  let(:password) { "correct horse battery staple" }
  let(:user) do
    create(
      :identity_user_record,
      organization_id: organization.id,
      username: "business-webauthn-owner",
      password: password,
      password_confirmation: password
    )
  end
  let!(:role_assignment) do
    Identity::Infrastructure::Persistence::RoleAssignmentRecord.create!(
      user_id: user.id,
      organization_id: organization.id,
      role_code: "owner",
      effective_from: 1.hour.ago,
      owner_approval_reference: SecureRandom.uuid,
      approved_by_user_id: approver.id
    )
  end
  let(:migration_owner) do
    Identity::Infrastructure::Persistence::OwnerIdentityRecord.create!(
      owner_code: "business-webauthn-migration-owner",
      display_name: "Business WebAuthn migration owner",
      status: "active"
    )
  end
  let(:migration_profile) do
    AccessControl::Infrastructure::Persistence::PermissionProfileRecord.create!(
      brand_id: brand.id,
      name: "Legacy WebAuthn migration",
      description: "Temporary Branch context for retained WebAuthn migration coverage",
      status: "active"
    )
  end
  let(:migration_revision) do
    AccessControl::Infrastructure::Persistence::PermissionProfileRevisionRecord.create!(
      permission_profile: migration_profile,
      brand_id: brand.id,
      version: 1,
      status: "published",
      created_by_owner_identity_id: migration_owner.id,
      published_at: Time.current
    )
  end
  let(:client) do
    WebAuthn::FakeClient.new(
      "http://localhost:5173",
      authenticator: WebAuthn::FakeAuthenticator.new
    )
  end

  it "registers, steps up an exact action once, and establishes a passwordless MFA session" do
    cookie, csrf = password_sign_in
    options = post_authenticated(
      "/api/v1/auth/migration/webauthn/registration/options",
      cookie: cookie,
      csrf: csrf,
      data: { branch_id: branch.id }
    )
    created = client.create(challenge: challenge(options), user_verified: true)
    registration = post_authenticated(
      "/api/v1/auth/migration/webauthn/registration/verification",
      cookie: cookie,
      csrf: csrf,
      data: {
        branch_id: branch.id,
        ceremony_id: options.fetch("ceremony_id"),
        credential: created,
        nickname: "Owner work passkey",
        transports: [ "internal" ],
        authenticator_attachment: "platform"
      },
      expected_status: :created
    )
    expect(registration.fetch("credential_id")).to be_present

    intent = {
      resource_type: "payment_refund",
      resource_reference: SecureRandom.uuid,
      approval_decision: "approve",
      attributes: { order_id: SecureRandom.uuid, amount: "120000" }
    }
    action_options = post_authenticated(
      "/api/v1/auth/migration/webauthn/action/options",
      cookie: cookie,
      csrf: csrf,
      data: {
        branch_id: branch.id,
        action_code: "pos.payments.refund.approve",
        intent: intent
      }
    )
    assertion = client.get(challenge: challenge(action_options), user_verified: true)
    action_verification_data = {
      branch_id: branch.id,
      action_code: "pos.payments.refund.approve",
      intent: intent,
      ceremony_id: action_options.fetch("ceremony_id"),
      credential: assertion
    }
    verified = post_authenticated(
      "/api/v1/auth/migration/webauthn/action/verification",
      cookie: cookie,
      csrf: csrf,
      data: action_verification_data,
      expected_status: :created
    )
    assurance = Identity::Infrastructure::Persistence::BusinessActionAssuranceRecord
      .find(verified.fetch("assurance_id"))
    expect(assurance).to have_attributes(
      user_id: user.id,
      session_id: session_id_from_cookie(cookie),
      branch_id: branch.id,
      action_code: "pos.payments.refund.approve"
    )

    post "/api/v1/auth/migration/webauthn/action/verification",
      params: action_verification_data,
      headers: authenticated_headers(cookie, csrf),
      as: :json
    expect(response).to have_http_status(:unauthorized)
    expect(
      Identity::Infrastructure::Persistence::BusinessActionAssuranceRecord
        .where(ceremony_id: action_options.fetch("ceremony_id")).count
    ).to eq(1)

    post "/api/v1/auth/migration/webauthn/authentication/options",
      params: {
        organization_id: organization.id,
        username: user.username,
        branch_id: branch.id
      },
      headers: origin_header,
      as: :json
    expect(response).to have_http_status(:ok), response.body
    authentication_options = response.parsed_body
    passwordless_assertion = client.get(
      challenge: challenge(authentication_options),
      user_verified: true
    )

    expect do
      post "/api/v1/auth/migration/webauthn/authentication/verification",
        params: {
          ceremony_id: authentication_options.fetch("ceremony_id"),
          credential: passwordless_assertion
        },
        headers: origin_header,
        as: :json
      expect(response).to have_http_status(:created), response.body
    end.to change(
      Identity::Infrastructure::Persistence::AuthenticationSessionRecord,
      :count
    ).by(1)
    new_cookie = response.headers.fetch("Set-Cookie").split(";", 2).first
    expect(session_id_from_cookie(new_cookie)).not_to eq(session_id_from_cookie(cookie))
    expect(Identity::Infrastructure::Persistence::SessionMfaAssuranceRecord).to exist(
      user_id: user.id,
      session_id: session_id_from_cookie(new_cookie),
      action_code: Identity::Application::Contracts::SessionMfaAssuranceEvidence::SESSION_ACTION_CODE
    )
  end

  it "isolates authenticated ceremony rate limits by Session behind one address" do
    first_cookie, first_csrf = password_sign_in
    second_user = create(
      :identity_user_record,
      organization_id: organization.id,
      username: "business-webauthn-second-owner",
      password: password,
      password_confirmation: password
    )
    Identity::Infrastructure::Persistence::RoleAssignmentRecord.create!(
      user_id: second_user.id,
      organization_id: organization.id,
      role_code: "owner",
      effective_from: 1.hour.ago,
      owner_approval_reference: SecureRandom.uuid,
      approved_by_user_id: approver.id
    )
    second_cookie, second_csrf = password_sign_in(account: second_user)

    10.times do
      post_authenticated(
        "/api/v1/auth/migration/webauthn/registration/options",
        cookie: first_cookie,
        csrf: first_csrf,
        data: { branch_id: branch.id }
      )
    end
    post "/api/v1/auth/migration/webauthn/registration/options",
      params: { branch_id: branch.id },
      headers: authenticated_headers(first_cookie, first_csrf),
      as: :json
    expect(response).to have_http_status(:too_many_requests)
    expect(response.parsed_body.dig("error", "code")).to eq("rate_limited")

    post_authenticated(
      "/api/v1/auth/migration/webauthn/registration/options",
      cookie: second_cookie,
      csrf: second_csrf,
      data: { branch_id: branch.id }
    )

    invalid_verification = {
      branch_id: branch.id,
      ceremony_id: SecureRandom.uuid,
      credential: { id: "missing-credential" }
    }
    10.times do
      post "/api/v1/auth/migration/webauthn/session/verification",
        params: invalid_verification,
        headers: authenticated_headers(first_cookie, first_csrf),
        as: :json
      expect(response).to have_http_status(:unauthorized)
    end
    post "/api/v1/auth/migration/webauthn/session/verification",
      params: invalid_verification,
      headers: authenticated_headers(first_cookie, first_csrf),
      as: :json
    expect(response).to have_http_status(:too_many_requests)

    post "/api/v1/auth/migration/webauthn/session/verification",
      params: invalid_verification,
      headers: authenticated_headers(second_cookie, second_csrf),
      as: :json
    expect(response).to have_http_status(:unauthorized)
  end

  it "rejects malformed, oversized, and deeply nested action intents without creating ceremonies" do
    cookie, csrf = password_sign_in
    initial_count = Identity::Infrastructure::Persistence::BusinessWebauthnCeremonyRecord.count
    deeply_nested = { "value" => "too-deep" }
    7.times { |index| deeply_nested = { "level_#{index}" => deeply_nested } }
    invalid_intents = [
      nil,
      {
        resource_type: "payment_refund",
        resource_reference: SecureRandom.uuid,
        approval_decision: "approve",
        attributes: "not-an-object"
      },
      {
        resource_type: "payment_refund",
        resource_reference: SecureRandom.uuid,
        approval_decision: "approve",
        attributes: { note: "x" * 1_001 }
      },
      {
        resource_type: "payment_refund",
        resource_reference: SecureRandom.uuid,
        approval_decision: "approve",
        attributes: deeply_nested
      }
    ]

    invalid_intents.each do |intent|
      post "/api/v1/auth/migration/webauthn/action/options",
        params: {
          branch_id: branch.id,
          action_code: "pos.payments.refund.approve",
          intent: intent
        },
        headers: authenticated_headers(cookie, csrf),
        as: :json

      expect(response).to have_http_status(:unprocessable_content), response.body
      expect(response.parsed_body.dig("error", "code")).to eq("invalid_action_intent")
    end

    post "/api/v1/auth/migration/webauthn/action/verification",
      params: {
        branch_id: branch.id,
        action_code: "pos.payments.refund.approve",
        ceremony_id: SecureRandom.uuid,
        credential: { id: "not-used" },
        intent: { resource_type: "INVALID", resource_reference: "target",
                  approval_decision: "approve", attributes: {} }
      },
      headers: authenticated_headers(cookie, csrf),
      as: :json
    expect(response).to have_http_status(:unprocessable_content), response.body
    expect(response.parsed_body.dig("error", "code")).to eq("invalid_action_intent")
    expect(Identity::Infrastructure::Persistence::BusinessWebauthnCeremonyRecord.count)
      .to eq(initial_count)
  end

  private

  def password_sign_in(account: user)
    post "/api/v1/auth/session",
      params: {
        brand_id: brand.id,
        username: account.username,
        password: password
      },
      headers: origin_header,
      as: :json
    expect(response).to have_http_status(:created), response.body
    csrf = response.parsed_body.dig("session", "csrf_token")
    membership = AccessControl::Infrastructure::Persistence::WorkforceBranchMembershipRecord.create!(
      user: account,
      brand_id: brand.id,
      branch_id: branch.id,
      permission_profile_revision: migration_revision,
      status: "active",
      assigned_at: Time.current,
      assigned_by_owner_identity_id: migration_owner.id
    )
    post_cookie = response.headers.fetch("Set-Cookie").split(";", 2).first
    patch "/api/v1/auth/session/branch",
      params: { membership_id: membership.id },
      headers: authenticated_headers(post_cookie, csrf),
      as: :json
    expect(response).to have_http_status(:no_content), response.body
    [
      post_cookie,
      csrf
    ]
  end

  def post_authenticated(path, cookie:, csrf:, data:, expected_status: :ok)
    post path,
      params: data,
      headers: authenticated_headers(cookie, csrf),
      as: :json
    expect(response).to have_http_status(expected_status), response.body
    response.parsed_body
  end

  def authenticated_headers(cookie, csrf)
    origin_header.merge("Cookie" => cookie, "X-CSRF-Token" => csrf)
  end

  def origin_header
    { "Origin" => "http://localhost:5173" }
  end

  def challenge(payload)
    payload.fetch("public_key").fetch("challenge")
  end

  def session_id_from_cookie(cookie)
    cookie.split("=", 2).fetch(1).split(".", 2).fetch(0)
  end
end
