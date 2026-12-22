require "rails_helper"

RSpec.describe Identity::Infrastructure::Adapters::PasswordOwnerAuthentication do
  PasswordOwnerRecord = Identity::Infrastructure::Persistence::OwnerIdentityRecord
  PasswordOwnerAssignmentRecord = Identity::Infrastructure::Persistence::OwnerBrandAssignmentRecord
  PasswordOwnerSessionRecord = Identity::Infrastructure::Persistence::OwnerAuthenticationSessionRecord
  PasswordOwnerReauthenticationRecord =
    Identity::Infrastructure::Persistence::OwnerPasswordReauthenticationRecord
  PasswordOwnerBrandRecord = BrandManagement::Infrastructure::Persistence::BrandRecord

  before do
    @now = Time.utc(2026, 12, 15, 3, 0, 0)
    @brand = PasswordOwnerBrandRecord.create!(
      name: "Hội An Coffee",
      slug: "hoi-an-coffee",
      platform_status: "active"
    )
    @owner = PasswordOwnerRecord.create!(
      email: "owner@example.test",
      display_name: "Brand Owner",
      owner_code: "owner.hoian",
      password: "correct horse battery staple",
      password_confirmation: "correct horse battery staple",
      password_changed_at: @now,
      status: "active",
      activated_at: @now
    )
    @assignment = PasswordOwnerAssignmentRecord.create!(
      owner_identity: @owner,
      brand_id: @brand.id,
      status: "active",
      assigned_at: @now,
      assigned_by_type: "system_migration",
      assigned_by_id: SecureRandom.uuid
    )
    @adapter = described_class.new(
      audit_log: PlatformAdministrationAuditLog.new,
      brand_directory: IdentityAdministrationComposition.brand_directory,
      clock: -> { @now }
    )
  end

  def call(operation, **input)
    @adapter.call(operation:, input:)
  end

  def sign_in(**overrides)
    call(
      :authentication_verify,
      brand_identifier: @brand.slug,
      owner_identifier: @owner.owner_code,
      password: "correct horse battery staple",
      **overrides
    )
  end

  it "issues a Brand-bound password session without requiring an MFA factor" do
    result = sign_in

    expect(result).to be_success
    expect(result.payload).to include(
      owner_identity_id: @owner.id,
      owner_name: @owner.display_name,
      brand_id: @brand.id,
      owner_brand_assignment_id: @assignment.id
    )
    expect(PasswordOwnerSessionRecord.last).to have_attributes(
      authentication_method: "password",
      brand_id: @brand.id,
        owner_brand_assignment_id: @assignment.id
    )

    authenticated = call(:authenticate_session, cookie_value: result.payload.fetch(:cookie_value))
    expect(authenticated).to be_success
    expect(authenticated.payload.fetch(:context)).to have_attributes(
      owner_identity_id: @owner.id,
      brand_id: @brand.id,
      owner_brand_assignment_id: @assignment.id
    )
  end

  it "returns the authenticated owner's display name without exposing an internal identifier" do
    result = call(:owner_profile, owner_identity_id: @owner.id)

    expect(result).to be_success
    expect(result.payload).to eq(owner_name: @owner.display_name)
    expect(result.payload.values).not_to include(@owner.id)
  end

  it "denies incorrect Brand/account combinations and Owners without an active assignment" do
    other_brand = PasswordOwnerBrandRecord.create!(
      name: "Other Brand",
      slug: "other-brand",
      platform_status: "active"
    )

    expect(sign_in(brand_identifier: other_brand.id)).not_to be_success
    set_assignment_state_for_authentication_fixture!(
      status: "ended", ended_at: @now, end_reason: "test"
    )
    expect(sign_in).not_to be_success
    expect(PasswordOwnerSessionRecord.count).to eq(0)
  end

  it "classifies normal Owner sign-in failures without exposing credentials" do
    inactive_brand = PasswordOwnerBrandRecord.create!(
      name: "Inactive Brand", slug: "inactive-brand", platform_status: "suspended"
    )
    inactive_owner = PasswordOwnerRecord.create!(
      email: "inactive-owner@example.test",
      display_name: "Inactive Owner",
      owner_code: "owner.inactive",
      password: "correct horse battery staple",
      password_confirmation: "correct horse battery staple",
      password_changed_at: @now,
      status: "suspended",
      activated_at: @now
    )

    expect(sign_in(brand_identifier: SecureRandom.uuid)).to have_attributes(
      success?: false, error_code: "brand_not_found"
    )
    expect(sign_in(brand_identifier: inactive_brand.slug)).to have_attributes(
      success?: false, error_code: "brand_inactive"
    )
    expect(sign_in(owner_identifier: "owner.unknown")).to have_attributes(
      success?: false, error_code: "account_not_found"
    )
    expect(sign_in(owner_identifier: inactive_owner.owner_code)).to have_attributes(
      success?: false, error_code: "account_inactive"
    )
    expect(sign_in(password: "wrong password value")).to have_attributes(
      success?: false, error_code: "invalid_password"
    )
  end

  it "invalidates the session when the Brand assignment is no longer active" do
    result = sign_in
    set_assignment_state_for_authentication_fixture!(status: "suspended", suspended_at: @now)

    expect(call(
      :authenticate_session,
      cookie_value: result.payload.fetch(:cookie_value)
    )).not_to be_success
  end

  it "verifies CSRF against the same opaque password session" do
    result = sign_in
    authenticated = call(:authenticate_session, cookie_value: result.payload.fetch(:cookie_value))
    context = authenticated.payload.fetch(:context)

    expect(call(
      :verify_csrf,
      context:,
      cookie_value: result.payload.fetch(:cookie_value),
      token: result.payload.fetch(:csrf_token)
    )).to be_success
    expect(call(
      :verify_csrf,
      context:,
      cookie_value: result.payload.fetch(:cookie_value),
      token: "wrong-token"
    )).not_to be_success
  end

  def set_assignment_state_for_authentication_fixture!(attributes)
    connection = ActiveRecord::Base.connection
    connection.execute(<<~SQL)
      ALTER TABLE owner_brand_assignments
        DISABLE TRIGGER owner_brand_assignments_protect_governance
    SQL
    @assignment.update!(attributes)
  ensure
    connection&.execute(<<~SQL)
      ALTER TABLE owner_brand_assignments
        ENABLE TRIGGER owner_brand_assignments_protect_governance
    SQL
  end

  it "uses fresh password reauthentication for a bound sensitive command and consumes it once" do
    result = sign_in
    context = call(
      :authenticate_session,
      cookie_value: result.payload.fetch(:cookie_value)
    ).payload.fetch(:context)
    intent = Identity::Application::Contracts::BusinessActionIntent.new(
      resource_type: "workforce_account",
      resource_reference: SecureRandom.uuid,
      approval_decision: "suspend",
      attributes: { "reason" => "security review" }
    )
    action_code = "platform.owner.workforce.suspend"

    verified = call(
      :step_up_verify,
      context:,
      action_code:,
      password: "correct horse battery staple",
      intent:
    )
    expect(verified).to be_success

    consumption_reference = SecureRandom.uuid
    expect(call(
      :assurance_valid,
      context:,
      action_code:,
      intent:,
      consume: true,
      consumption_reference:
    )).to be_success
    expect(call(
      :assurance_valid,
      context:,
      action_code:,
      intent:,
      consume: true,
      consumption_reference: SecureRandom.uuid
    )).not_to be_success
    expect(PasswordOwnerReauthenticationRecord.last).to have_attributes(
      consumed_at: @now,
      consumption_reference:
    )
  end

  it "locks password verification after repeated failures without creating a Session" do
    described_class::MAX_ATTEMPTS.times do
      expect(sign_in(password: "wrong password value")).not_to be_success
    end

    expect(@owner.reload.password_locked_at).to eq(@now)
    expect(sign_in).not_to be_success
    expect(PasswordOwnerSessionRecord.count).to eq(0)
  end
end
