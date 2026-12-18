require "rails_helper"

RSpec.describe "Owner privileged command authorization", type: :request do
  let(:brand) { create(:brand_record) }
  let(:branch) { create(:branch_record, brand:) }
  let(:other_brand) { create(:brand_record) }
  let(:other_branch) { create(:branch_record, brand: other_brand) }
  let(:owner_password) { "owner correct horse battery staple" }
  let(:owner) do
    Identity::Infrastructure::Persistence::OwnerIdentityRecord.create!(
      email: "privileged-owner@example.test",
      display_name: "Privileged Owner",
      owner_code: "privileged-owner",
      password: owner_password,
      password_confirmation: owner_password,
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
  let!(:other_workforce_user) do
    create(:identity_user_record, brand_id: other_brand.id, username: "foreign-query-user")
  end
  let(:session_secret) { SecureRandom.urlsafe_base64(32) }
  let(:csrf_token) { SecureRandom.urlsafe_base64(32) }
  let!(:session) do
    Identity::Infrastructure::Persistence::OwnerAuthenticationSessionRecord.create!(
      owner_identity_id: owner.id,
      owner_brand_assignment_id: assignment.id,
      brand_id: brand.id,
      authentication_method: "password",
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
      "branch_id" => branch.id,
      "bank_name" => "Disposable Test Bank",
      "account_holder" => "DISPOSABLE BENEFICIARY",
      "account_number" => "000011112222",
      "qr_payload" => nil
    }
    intent = command_intent(input)
    reauthentication_id = complete_step_up(intent:)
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

    reauthentication = Identity::Infrastructure::Persistence::OwnerPasswordReauthenticationRecord
      .find(reauthentication_id)
    expect(reauthentication).to have_attributes(
      command_intent_digest: Identity::Application::Contracts::BusinessActionIntent.new(
        resource_type: intent.fetch("resource_type"),
        resource_reference: intent.fetch("resource_reference"),
        approval_decision: intent.fetch("approval_decision"),
        attributes: intent.fetch("attributes")
      ).digest
    )
    expect(reauthentication.consumed_at).to be_present
    expect(reauthentication.consumption_reference).to be_present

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

  it "rejects malformed Owner command intents before password reauthentication" do
    initial_count = Identity::Infrastructure::Persistence::OwnerPasswordReauthenticationRecord.count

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
    expect(Identity::Infrastructure::Persistence::OwnerPasswordReauthenticationRecord.count)
      .to eq(initial_count)
  end

  it "requires and consumes exact Owner step-up before issuing workforce recovery" do
    workforce_user = create(
      :identity_user_record,
      brand_id: brand.id,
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

    reauthentication_id = complete_step_up(
      action_code: "platform.owner.workforce.recovery.issue",
      target_id: workforce_user.id,
      intent:
    )

    expect do
      post path, params: input.except("user_id"), headers: owner_headers, as: :json
    end.to change { workforce_user.reload.reset_password_sent_at }.from(nil)
    expect(response).to have_http_status(:created), response.body
    expect(response.parsed_body.dig("data", "delivery_token")).to be_present
    reauthentication = Identity::Infrastructure::Persistence::OwnerPasswordReauthenticationRecord
      .find(reauthentication_id)
    expect(reauthentication).to have_attributes(
      action_code: "platform.owner.workforce.recovery.issue",
      target_id: workforce_user.id,
      command_intent_digest: Identity::Application::Contracts::BusinessActionIntent.new(
        resource_type: intent.fetch("resource_type"),
        resource_reference: intent.fetch("resource_reference"),
        approval_decision: intent.fetch("approval_decision"),
        attributes: intent.fetch("attributes")
      ).digest
    )
    expect(reauthentication.consumed_at).to be_present
    expect(reauthentication.consumption_reference).to be_present

    issued_at = workforce_user.reload.reset_password_sent_at
    expect do
      post path, params: input.except("user_id"), headers: owner_headers, as: :json
    end.not_to change { workforce_user.reload.reset_password_sent_at }
    expect(response).to have_http_status(:forbidden), response.body
    expect(workforce_user.reset_password_sent_at).to eq(issued_at)
  end

  it "reads Branch onboarding through the Owner-scoped operation query" do
    create_branch_onboarding_profile(branch, brand)
    create_branch_onboarding_profile(other_branch, other_brand)

    get "/api/v1/owner/administration/branch-onboarding", headers: owner_headers, as: :json
    expect(response).to have_http_status(:ok), response.body
    onboarding = response.parsed_body.dig("data", "onboarding")
    expect(onboarding).to be_an(Array)
    expect(onboarding.map { |row| row.fetch("branch_id") }).to include(branch.id)
    expect(onboarding.map { |row| row.fetch("branch_id") }).not_to include(other_branch.id)
    expect(response.parsed_body.to_json).not_to include(other_brand.id)

    revoke_owner_assignment!
    get "/api/v1/owner/administration/branch-onboarding", headers: owner_headers, as: :json
    expect(response).to have_http_status(:unauthorized), response.body
  end

  it "reads integration status through the Owner-scoped operation query" do
    expect(other_brand.id).not_to eq(brand.id)
    get "/api/v1/owner/administration/integrations", headers: owner_headers, as: :json
    expect(response).to have_http_status(:ok), response.body
    integrations = response.parsed_body.dig("data", "integrations")
    expect(integrations).to be_an(Array)
    expect(integrations).not_to be_empty
    expect(response.parsed_body.dig("data", "brand_id")).to be_nil

    revoke_owner_assignment!
    get "/api/v1/owner/administration/integrations", headers: owner_headers, as: :json
    expect(response).to have_http_status(:unauthorized), response.body
  end

  it "reads workforce through the Owner-scoped operation query" do
    own_user = create(:identity_user_record, brand_id: brand.id, username: "owned-query-user")

    get "/api/v1/owner/administration/workforce", headers: owner_headers, as: :json
    expect(response).to have_http_status(:ok), response.body
    identities = response.parsed_body.dig("data", "identities")
    expect(identities).to be_an(Array)
    expect(identities.map { |row| row.fetch("id") }).to include(own_user.id)
    expect(identities.map { |row| row.fetch("id") }).not_to include(other_workforce_user.id)

    revoke_owner_assignment!
    get "/api/v1/owner/administration/workforce", headers: owner_headers, as: :json
    expect(response).to have_http_status(:unauthorized), response.body
  end

  it "reads bank beneficiary configurations through the Owner-scoped operation query" do
    foreign_owner = create_owner_for_brand(other_brand)
    configure_beneficiary(brand:, branch:, owner_assignment: assignment, account_number: "000011112222")
    configure_beneficiary(
      brand: other_brand, branch: other_branch, owner_assignment: foreign_owner.fetch(:assignment),
      account_number: "333344445555"
    )

    get "/api/v1/owner/administration/bank-beneficiary-configurations",
      headers: owner_headers, as: :json
    expect(response).to have_http_status(:ok), response.body
    configurations = response.parsed_body.dig("data", "configurations")
    expect(configurations).to be_an(Array)
    expect(configurations.map { |row| row.fetch("brand_id") }).to include(brand.id)
    expect(configurations.map { |row| row.fetch("brand_id") }).not_to include(other_brand.id)
    expect(response.parsed_body.to_json).not_to include(other_branch.id)

    revoke_owner_assignment!
    get "/api/v1/owner/administration/bank-beneficiary-configurations",
      headers: owner_headers, as: :json
    expect(response).to have_http_status(:unauthorized), response.body
  end

  it "reads support access through the Owner-scoped operation query" do
    root = create_platform_root_for_query
    create_support_grant(root.id, brand.id)
    create_support_grant(root.id, other_brand.id)

    get "/api/v1/owner/administration/support-access", headers: owner_headers, as: :json
    expect(response).to have_http_status(:ok), response.body
    grants = response.parsed_body.dig("data", "grants")
    expect(grants).to be_an(Array)
    expect(grants.map { |row| row.fetch("brand_id") }).to include(brand.id)
    expect(grants.map { |row| row.fetch("brand_id") }).not_to include(other_brand.id)

    revoke_owner_assignment!
    get "/api/v1/owner/administration/support-access", headers: owner_headers, as: :json
    expect(response).to have_http_status(:unauthorized), response.body
  end

  it "reads governance proposals through the Owner-scoped operation query" do
    policy = Identity::Infrastructure::Persistence::OwnerGovernancePolicyRecord
      .find_by!(version: "qualified-majority-v2")
    own_proposal = create_governance_proposal(brand:, target_owner: owner, policy:)
    foreign_owner = create_owner_for_brand(other_brand)
    create_governance_proposal(
      brand: other_brand, target_owner: foreign_owner.fetch(:identity), policy:
    )

    get "/api/v1/owner/administration/governance-proposals", headers: owner_headers, as: :json
    expect(response).to have_http_status(:ok), response.body
    proposals = response.parsed_body.dig("data", "proposals")
    expect(proposals).to be_an(Array)
    expect(proposals.map { |row| row.fetch("brand_id") }).to include(brand.id)
    expect(proposals.map { |row| row.fetch("brand_id") }).not_to include(other_brand.id)

    revoke_owner_assignment!(proposal: own_proposal)
    get "/api/v1/owner/administration/governance-proposals", headers: owner_headers, as: :json
    expect(response).to have_http_status(:unauthorized), response.body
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
    post "/api/v1/owner/step-up/verification",
      params: {
        action_code:,
        password: owner_password,
        target_id:,
        intent:
      },
      headers: owner_headers,
      as: :json
    expect(response).to have_http_status(:ok), response.body
    Identity::Infrastructure::Persistence::OwnerPasswordReauthenticationRecord
      .order(created_at: :desc).pick(:id)
  end

  def owner_headers
    {
      "Origin" => "http://localhost:5173",
      "Cookie" => "#{Rails.configuration.x.platform_auth.owner_session_cookie_name}=" \
        "#{session.id}.#{session_secret}",
      "X-Owner-CSRF-Token" => csrf_token
    }
  end

  def create_branch_onboarding_profile(target_branch, target_brand)
    BrandManagement::Infrastructure::Persistence::BranchOperationalProfileRecord.create!(
      branch_id: target_branch.id,
      brand_id: target_brand.id,
      created_by_actor_id: owner.id,
      updated_by_actor_id: owner.id,
      created_by_actor_type: "brand_owner",
      updated_by_actor_type: "brand_owner",
      onboarding_status: "configuring",
      prerequisites: {},
      operational_settings: {},
      created_at: Time.current,
      updated_at: Time.current
    )
  end

  def create_owner_for_brand(target_brand)
    foreign_owner = Identity::Infrastructure::Persistence::OwnerIdentityRecord.create!(
      email: "foreign-query-owner-#{SecureRandom.hex(4)}@example.test",
      display_name: "Foreign Query Owner",
      owner_code: "foreign-query-owner-#{SecureRandom.hex(4)}",
      password: owner_password,
      password_confirmation: owner_password,
      status: "active",
      activated_at: Time.current
    )
    foreign_assignment = Identity::Infrastructure::Persistence::OwnerBrandAssignmentRecord.create!(
      brand_id: target_brand.id,
      owner_identity_id: foreign_owner.id,
      status: "active",
      assigned_at: Time.current,
      assigned_by_type: "system_migration",
      assigned_by_id: SecureRandom.uuid
    )
    { identity: foreign_owner, assignment: foreign_assignment }
  end

  def revoke_owner_assignment!(proposal: nil)
    create_owner_for_brand(brand) unless Identity::Infrastructure::Persistence::OwnerBrandAssignmentRecord
      .where(brand_id: brand.id, status: "active").where.not(id: assignment.id).exists?
    policy = Identity::Infrastructure::Persistence::OwnerGovernancePolicyRecord
      .find_by!(version: "qualified-majority-v2")
    proposal ||= Identity::Infrastructure::Persistence::OwnerAssignmentProposalRecord.create!(
      brand_id: brand.id,
      target_owner_identity_id: owner.id,
      target_assignment_id: assignment.id,
      action: "emergency_suspend",
      status: "under_review",
      governance_policy: policy,
      eligible_assignment_ids: [],
      proposed_by_type: "platform_root",
      proposed_by_id: SecureRandom.uuid,
      reason: "Owner query scope revocation evidence",
      root_countersign_required: false,
      expires_at: 72.hours.from_now,
      review_expires_at: 72.hours.from_now,
      policy_version: policy.version,
      approval_threshold: 0,
      decision_rule: "root_emergency_containment",
      correlation_id: SecureRandom.uuid
    )
    assignment.update!(status: "suspended", suspended_at: Time.current, suspension_proposal_id: proposal.id)
  end

  def configure_beneficiary(brand:, branch:, owner_assignment:, account_number:)
    Payments::Application::UseCases::AdministerBeneficiaryConfiguration.new(
      repository: Payments::Infrastructure::Adapters::ActiveRecordBeneficiaryConfigurationRepository.new,
      protection: Payments::Infrastructure::Adapters::BankTransferBeneficiarySecurity.new,
      unit_of_work: Payments::Infrastructure::Persistence::ActiveRecordUnitOfWork.new
    ).configure(
      brand_id: brand.id,
      branch_id: branch.id,
      owner_assignment_id: owner_assignment.id,
      bank_name: "Query Evidence Bank",
      account_holder: "QUERY EVIDENCE",
      account_number:
    )
  end

  def create_platform_root_for_query
    Identity::Infrastructure::Persistence::PlatformRootIdentityRecord.create!(
      email: "query-root-#{SecureRandom.hex(4)}@example.test",
      display_name: "Query Root",
      webauthn_user_handle: "query-root-#{SecureRandom.hex(4)}",
      status: "pending_bootstrap",
      created_at: Time.current,
      updated_at: Time.current
    )
  end

  def create_support_grant(root_id, target_brand_id)
    Platform::Administration::Infrastructure::Persistence::SupportAccessGrantRecord.create!(
      brand_id: target_brand_id,
      requested_by_root_id: root_id,
      status: "requested",
      business_justification: "Owner query scope evidence",
      scope: {},
      read_only: true,
      starts_at: 1.minute.ago,
      expires_at: 1.hour.from_now,
      created_at: Time.current,
      updated_at: Time.current
    )
  end

  def create_governance_proposal(brand:, target_owner:, policy:)
    Identity::Infrastructure::Persistence::OwnerAssignmentProposalRecord.create!(
      brand_id: brand.id,
      target_owner_identity_id: target_owner.id,
      target_assignment_id: Identity::Infrastructure::Persistence::OwnerBrandAssignmentRecord
        .find_by(brand_id: brand.id, owner_identity_id: target_owner.id)&.id,
      action: "emergency_suspend",
      status: "under_review",
      governance_policy: policy,
      eligible_assignment_ids: [],
      proposed_by_type: "platform_root",
      proposed_by_id: SecureRandom.uuid,
      reason: "Owner query scope evidence",
      root_countersign_required: false,
      expires_at: 72.hours.from_now,
      review_expires_at: 72.hours.from_now,
      policy_version: policy.version,
      approval_threshold: 0,
      decision_rule: "root_emergency_containment",
      correlation_id: SecureRandom.uuid
    )
  end
end
