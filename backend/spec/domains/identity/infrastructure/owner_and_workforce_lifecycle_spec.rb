require "rails_helper"
require "webauthn/fake_client"

RSpec.describe "Owner and workforce lifecycle completion" do
  include ActiveSupport::Testing::TimeHelpers

  before do
    Identity::Infrastructure::Persistence::OwnerGovernancePolicyRecord.find_or_create_by!(
      version: "provisional-v1"
    ) do |policy|
      policy.assign_attributes(
        status: "provisional",
        addition_rule: "unanimous_active_owners",
        removal_rule: "unanimous_non_target_owners",
        root_countersign_removal: true,
        protect_final_active_owner: true,
        effective_from: Time.current,
        rules: {
          "policy_version" => "provisional-v1",
          "addition_threshold" => "unanimous_active_owners",
          "removal_threshold" => "unanimous_non_target_owners",
          "root_countersign_removal" => true,
          "protect_final_active_owner" => true
        }
      )
    end
  end

  let(:audit_log) { PlatformAdministrationAuditLog.new }
  let(:owner_repository) do
    BrandOwnerAdministrationRepository.new(
      audit_log:,
      bank_beneficiary_administration: Payments::Application::UseCases::AdministerBeneficiaryConfiguration.new(
        repository:
          Payments::Infrastructure::Adapters::ActiveRecordBeneficiaryConfigurationRepository.new,
        protection: Payments::Infrastructure::Adapters::BankTransferBeneficiarySecurity.new(
          encoded_key: Base64.strict_encode64("b" * 32)
        ),
        unit_of_work: Payments::Infrastructure::Persistence::ActiveRecordUnitOfWork.new
      )
    )
  end
  let(:platform_repository) { PlatformAdministrationRepository.new }
  let(:owner_authentication) do
    Identity::Application::UseCases::OwnerAuthentication.new(
      adapter: Identity::Infrastructure::Adapters::WebauthnOwnerAuthentication.new(audit_log:)
    )
  end

  def root_record
    @root_record ||= Identity::Infrastructure::Persistence::PlatformRootIdentityRecord.create!(
      singleton_key: 1,
      email: "root@example.test",
      display_name: "Root",
      webauthn_user_handle: WebAuthn.generate_user_id,
      status: "active",
      activated_at: Time.current
    )
  end

  def platform_context
    Identity::Application::Contracts::TrustedPlatformContext.__send__(
      :issue,
      root_identity_id: root_record.id,
      session_id: SecureRandom.uuid,
      security_version: root_record.security_version
    )
  end

  def create_owner(brand:, suffix:, credential: true)
    owner = Identity::Infrastructure::Persistence::OwnerIdentityRecord.create!(
      email: "owner-#{suffix}@example.test",
      display_name: "Owner #{suffix}",
      webauthn_user_handle: WebAuthn.generate_user_id,
      status: "active",
      activated_at: Time.current
    )
    membership = Identity::Infrastructure::Persistence::BrandOwnerMembershipRecord.create!(
      brand_id: brand.id,
      owner_identity_id: owner.id,
      status: "active",
      generation: 1,
      effective_from: Time.current,
      governance_policy_version: "provisional-v1",
      transition_actor_type: "platform_root",
      transition_actor_id: root_record.id
    )
    credential_record = if credential
      Identity::Infrastructure::Persistence::OwnerWebauthnCredentialRecord.create!(
        owner_identity_id: owner.id,
        credential_id: "credential-#{SecureRandom.hex(12)}",
        public_key: "test-public-key",
        sign_count: 0,
        nickname: "Existing factor",
        transports: [],
        backup_eligible: false,
        backed_up: false
      )
    end
    [ owner, membership, credential_record ]
  end

  def owner_session(owner:, credential:)
    session = Identity::Infrastructure::Persistence::OwnerAuthenticationSessionRecord.create!(
      owner_identity_id: owner.id,
      authenticated_credential_id: credential.id,
      secret_verifier_digest: "a" * 64,
      csrf_verifier_digest: "b" * 64,
      authenticated_at: Time.current,
      last_seen_at: Time.current,
      idle_expires_at: 15.minutes.from_now,
      absolute_expires_at: 8.hours.from_now,
      security_version: owner.security_version
    )
    context = Identity::Application::Contracts::TrustedOwnerContext.__send__(
      :issue,
      owner_identity_id: owner.id,
      session_id: session.id,
      security_version: owner.security_version
    )
    [ session, context ]
  end

  def real_owner_credential(owner:, client:)
    options = WebAuthn::Credential.options_for_create(
      user: { id: owner.webauthn_user_handle, name: owner.email, display_name: owner.display_name },
      authenticator_selection: { user_verification: "required" }
    )
    json = options.as_json
    credential = client.create(
      challenge: json.fetch("challenge") { json.fetch(:challenge) },
      user_verified: true
    )
    verified = WebAuthn::Credential.from_create(credential)
    verified.verify(options.challenge, user_verification: true)
    record = Identity::Infrastructure::Persistence::OwnerWebauthnCredentialRecord.create!(
      owner_identity_id: owner.id,
      credential_id: verified.id,
      public_key: verified.public_key,
      sign_count: verified.sign_count,
      nickname: "Real factor",
      transports: [],
      backup_eligible: verified.backup_eligible? == true,
      backed_up: verified.backed_up? == true
    )
    [ record, credential ]
  end

  def owner_assertion(client, public_key)
    client.get(
      challenge: public_key.fetch("challenge") { public_key.fetch(:challenge) },
      user_verified: true
    )
  end

  def create_workforce(owner_context:, brand:, branch:, role_code:)
    invited = owner_repository.invite_workforce(
      context: owner_context,
      brand_id: brand.id,
      organization_id: branch.organization_id,
      branch_id: branch.id,
      role_code:,
      email: "#{role_code}-#{SecureRandom.hex(4)}@example.test",
      username: "#{role_code}-#{SecureRandom.hex(4)}"
    )
    accepted = WorkforceAccessInvitationAcceptance.new.accept(
      token: invited.fetch(:delivery_token),
      password: "Secure workforce password 2026!",
      password_confirmation: "Secure workforce password 2026!"
    )
    Identity::Infrastructure::Persistence::UserRecord.find(accepted.fetch(:user_id))
  end

  def authorization_context(user)
    actor = Identity::Application::Contracts::AuthenticatedActor.new(
      user_id: user.id,
      organization_id: user.organization_id,
      session_id: SecureRandom.uuid
    )
    Identity::Application::Contracts::TrustedAuthorizationContext.__send__(
      :issue_from_verified_actor, actor
    )
  end

  def emergency_review_fixture(brand:, suffix:)
    proposer, = create_owner(brand:, suffix: "#{suffix}-proposer")
    reviewer, reviewer_membership, reviewer_credential = create_owner(
      brand:, suffix: "#{suffix}-reviewer"
    )
    target, target_membership, target_credential = create_owner(
      brand:, suffix: "#{suffix}-target"
    )
    target_session, = owner_session(owner: target, credential: target_credential)
    _proposer_session, proposer_context = owner_session(
      owner: proposer,
      credential: Identity::Infrastructure::Persistence::OwnerWebauthnCredentialRecord.find_by!(
        owner_identity_id: proposer.id
      )
    )
    reviewer_session, reviewer_context = owner_session(
      owner: reviewer,
      credential: reviewer_credential
    )
    created = owner_repository.create_governance_proposal(
      context: proposer_context,
      brand_id: brand.id,
      action: "emergency_suspend",
      reason: "Credible compromise requires temporary containment",
      target_membership_id: target_membership.id
    ).fetch(:proposal)
    proposal = platform_repository.decide_owner_governance(
      context: platform_context,
      id: created.fetch(:id),
      decision: "approve",
      reason: "Security evidence supports temporary containment"
    ).fetch(:proposal)

    {
      proposal:,
      reviewer:,
      reviewer_membership:,
      reviewer_session:,
      reviewer_context:,
      target_membership:,
      target_session:
    }
  end

  it "loads the Owner dashboard through context-owned administration contracts" do
    brand = create(:brand_record)
    owner, membership, credential = create_owner(brand:, suffix: "dashboard")
    _session, context = owner_session(owner:, credential:)
    brand.update!(platform_status: "closed")

    result = OwnerAdministrationComposition.use_case.call(
      operation: :dashboard,
      context:
    )

    expect(result).to be_success
    expect(result.data.fetch(:owner)).to include(id: owner.id)
    expect(result.data.fetch(:memberships)).to include(
      include(id: membership.id, brand: include(id: brand.id, status: "closed"))
    )
    expect(result.data.fetch(:owner_memberships))
      .to include(include(id: membership.id, brand_id: brand.id, status: "active"))
    expect(result.data.fetch(:credentials)).to include(include(id: credential.id))
  end

  it "provisions the existing Brand Owner as a Branch-assigned business user without duplicating Owner identity" do
    organization = create(:organization_record)
    brand = organization.owning_brand
    branch = create(
      :branch_record,
      brand: brand,
      organization: organization,
      platform_status: "suspended"
    )
    owner, membership, credential = create_owner(brand: brand, suffix: "business-access")
    _session, context = owner_session(owner: owner, credential: credential)

    invited = owner_repository.invite_owner_workforce(
      context: context,
      brand_id: brand.id,
      organization_id: organization.id,
      branch_id: branch.id,
      username: "owner-business-access"
    )

    expect(invited.dig(:invitation, :email)).to eq(owner.email)
    expect(invited.dig(:invitation, :role_code)).to eq("owner")
    accepted = WorkforceAccessInvitationAcceptance.new.accept(
      token: invited.fetch(:delivery_token),
      password: "Secure workforce password 2026!",
      password_confirmation: "Secure workforce password 2026!"
    )
    user = Identity::Infrastructure::Persistence::UserRecord.find(accepted.fetch(:user_id))
    role = user.role_assignments.find_by!(role_code: "owner")
    employee = user.user_employee_links.find_by!(organization_id: organization.id).employee_id

    expect(role).to have_attributes(
      organization_id: organization.id,
      brand_id: nil,
      branch_id: nil,
      approved_by_owner_membership_id: membership.id
    )
    expect(
      Workforce::Infrastructure::Persistence::EmployeeBranchAssignmentRecord.find_by!(
        employee_id: employee,
        branch_id: branch.id
      )
    ).to be_present
    expect(Identity::Infrastructure::Persistence::OwnerIdentityRecord.where(id: owner.id).count).to eq(1)
  end

  it "configures the beneficiary prerequisite while an in-scope Branch is suspended for onboarding" do
    organization = create(:organization_record)
    brand = organization.owning_brand
    branch = create(
      :branch_record,
      brand: brand,
      organization: organization,
      platform_status: "suspended"
    )
    owner, membership, credential = create_owner(brand: brand, suffix: "onboarding-beneficiary")
    _session, context = owner_session(owner: owner, credential: credential)

    configured = owner_repository.configure_bank_beneficiary(
      context: context,
      brand_id: brand.id,
      organization_id: organization.id,
      branch_id: branch.id,
      bank_name: "Onboarding Bank",
      account_holder: "AFTER FOUR TEST",
      account_number: "000011112222"
    )

    expect(configured.dig(:configuration, :branch_id)).to eq(branch.id)
    expect(configured.dig(:configuration, :status)).to eq("active")
    expect(configured.dig(:configuration, :masked_account_number)).to eq("••••2222")
    expect(membership.reload.status).to eq("active")
  end

  it "delegates Staff invitations to an assigned Manager during authorized Branch onboarding" do
    organization = create(:organization_record)
    brand = organization.owning_brand
    owner, _membership, credential = create_owner(brand: brand, suffix: "onboarding-delegation")
    _session, context = owner_session(owner: owner, credential: credential)
    created = owner_repository.create_branch(
      context: context,
      brand_id: brand.id,
      organization_id: organization.id,
      name: "Onboarding delegation Branch",
      timezone_name: "Asia/Tokyo"
    )
    branch = Organization::Infrastructure::Persistence::BranchRecord.find(
      created.dig(:branch, :id)
    )
    manager = create_workforce(
      owner_context: context,
      brand: brand,
      branch: branch,
      role_code: "branch_manager"
    )

    delegated = owner_repository.create_workforce_delegation(
      context: context,
      brand_id: brand.id,
      organization_id: organization.id,
      branch_id: branch.id,
      manager_user_id: manager.id,
      duration_hours: 24
    )

    expect(branch.reload.platform_status).to eq("suspended")
    expect(delegated.fetch(:delegation)).to include(
      branch_id: branch.id,
      manager_user_id: manager.id,
      status: "active"
    )
  end

  it "keeps one Owner identity's multi-Brand memberships and electorates independently scoped" do
    brand_a = create(:brand_record)
    brand_b = create(:brand_record)
    owner, membership_a, credential = create_owner(brand: brand_a, suffix: "multi-brand-owner")
    membership_b = Identity::Infrastructure::Persistence::BrandOwnerMembershipRecord.create!(
      brand_id: brand_b.id,
      owner_identity_id: owner.id,
      status: "active",
      generation: 1,
      effective_from: Time.current,
      governance_policy_version: "qualified-majority-v2",
      transition_actor_type: "platform_root",
      transition_actor_id: root_record.id
    )
    second_owner, second_membership_a, second_credential = create_owner(
      brand: brand_a, suffix: "multi-brand-second"
    )
    second_membership_b = Identity::Infrastructure::Persistence::BrandOwnerMembershipRecord.create!(
      brand_id: brand_b.id,
      owner_identity_id: second_owner.id,
      status: "active",
      generation: 1,
      effective_from: Time.current,
      governance_policy_version: "qualified-majority-v2",
      transition_actor_type: "platform_root",
      transition_actor_id: root_record.id
    )
    _session, context = owner_session(owner:, credential:)
    second_session, = owner_session(owner: second_owner, credential: second_credential)

    dashboard = owner_repository.dashboard(context:)
    expect(dashboard.fetch(:memberships).map { |item| item.dig(:brand, :id) })
      .to contain_exactly(brand_a.id, brand_b.id)

    proposal = owner_repository.create_governance_proposal(
      context:,
      brand_id: brand_a.id,
      action: "add",
      reason: "Brand A electorate must not include Brand B memberships",
      target_email: "multi-brand-target@example.test",
      target_display_name: "Multi-Brand target"
    ).fetch(:proposal)
    expect(proposal.fetch(:eligible_membership_ids)).to contain_exactly(
      membership_a.id,
      second_membership_a.id
    )
    expect(proposal.fetch(:eligible_membership_ids)).not_to include(
      membership_b.id,
      second_membership_b.id
    )

    expect do
      Identity::Infrastructure::Persistence::OwnerMembershipDecisionRecord.create!(
        proposal_id: proposal.fetch(:id),
        decider_type: "brand_owner",
        decider_id: second_owner.id,
        decider_membership_id: second_membership_b.id,
        decision: "approve",
        reason: "Cross-Brand membership must not authorize Brand A",
        authentication_session_id: second_session.id,
        assurance_level: "owner_session",
        decided_at: Time.current
      )
    end.to raise_error(ActiveRecord::StatementInvalid, /eligible proposal evidence/)
    expect(membership_b.reload.status).to eq("active")
    expect(second_membership_b.reload.status).to eq("active")
    expect(Identity::Infrastructure::Persistence::OwnerMembershipProposalRecord.where(
      brand_id: brand_b.id
    )).to be_empty
  end

  it "recovers an Owner identity without altering its Brand memberships" do
    brand = create(:brand_record)
    owner, membership, old_credential = create_owner(brand:, suffix: "recovery")
    old_session, = owner_session(owner:, credential: old_credential)
    issued = platform_repository.issue_owner_recovery(
      context: platform_context,
      id: owner.id,
      reason: "Owner reported total authenticator loss"
    )
    token = issued.fetch(:delivery_token)
    expect(old_session.reload.revoked_at).to be_present

    options = owner_authentication.call(operation: :recovery_options, token:)
    client = WebAuthn::FakeClient.new("http://localhost:5173")
    credential = client.create(
      challenge: options.payload.fetch(:public_key).fetch("challenge") {
        options.payload.fetch(:public_key).fetch(:challenge)
      },
      user_verified: true
    )
    recovered = owner_authentication.call(
      operation: :recovery_verify,
      token:,
      ceremony_id: options.payload.fetch(:ceremony_id),
      credential:,
      nickname: "Recovered Owner factor"
    )

    expect(recovered).to be_success
    expect(old_credential.reload.revoked_at).to be_present
    expect(membership.reload).to have_attributes(status: "active")
    expect(owner.reload).to have_attributes(status: "active")
    expect(owner_authentication.call(operation: :recovery_options, token:)).not_to be_success
  end

  it "lets a sole Owner appoint the second equal Owner at the exact 48-hour boundary" do
    brand = create(:brand_record)
    owner, _membership, credential = create_owner(brand:, suffix: "sole-owner-addition")
    _session, context = owner_session(owner:, credential:)

    proposal = owner_repository.create_governance_proposal(
      context:,
      brand_id: brand.id,
      action: "add",
      reason: "Appoint the second equal Owner",
      target_email: "second-equal-owner@example.test",
      target_display_name: "Second equal Owner"
    ).fetch(:proposal)
    proposal_record = Identity::Infrastructure::Persistence::OwnerMembershipProposalRecord.find(
      proposal.fetch(:id)
    )
    expect(proposal).to include(
      status: "scheduled",
      approval_threshold: 1,
      root_countersign_required: false
    )
    expect(proposal.fetch(:notice_ends_at) - proposal_record.created_at).to be_within(0.1).of(48.hours)
    decisions = Identity::Infrastructure::Persistence::OwnerMembershipDecisionRecord.where(
      proposal_id: proposal.fetch(:id)
    )
    expect(decisions.pluck(:decider_type, :decider_id, :decision)).to contain_exactly(
      [ "brand_owner", owner.id, "approve" ]
    )
    expect(Identity::Infrastructure::Persistence::OwnerInvitationRecord.where(
      membership_proposal_id: proposal.fetch(:id)
    )).to be_empty

    result = OwnerGovernanceLifecycle.new.resolve!(
      proposal.fetch(:id),
      now: proposal.fetch(:notice_ends_at)
    )

    expect(result.proposal.status).to eq("executed")
    invitation = Identity::Infrastructure::Persistence::OwnerInvitationRecord.find_by!(
      membership_proposal_id: proposal.fetch(:id)
    )
    expect(Identity::Infrastructure::Persistence::BrandOwnerMembershipRecord.find_by!(
      owner_invitation_id: invitation.id
    )).to have_attributes(status: "invited", governance_policy_version: "qualified-majority-v2")
    expect(decisions.where(decider_type: "platform_root")).to be_empty
  end

  it "expires an unaccepted governance invitation and permits the same target to be proposed again" do
    brand = create(:brand_record)
    owner, _membership, credential = create_owner(brand:, suffix: "expired-add-proposer")
    _session, context = owner_session(owner:, credential:)
    target_email = "expired-add-target@example.test"

    first_proposal = owner_repository.create_governance_proposal(
      context:,
      brand_id: brand.id,
      action: "add",
      reason: "First appointment attempt",
      target_email:,
      target_display_name: "Expired add target"
    ).fetch(:proposal)
    OwnerGovernanceLifecycle.new.resolve!(
      first_proposal.fetch(:id),
      now: first_proposal.fetch(:notice_ends_at)
    )
    first_invitation = Identity::Infrastructure::Persistence::OwnerInvitationRecord.find_by!(
      membership_proposal_id: first_proposal.fetch(:id)
    )
    first_membership = Identity::Infrastructure::Persistence::BrandOwnerMembershipRecord.find_by!(
      owner_invitation_id: first_invitation.id
    )

    travel_to(first_invitation.expires_at, with_usec: true) do
      second_proposal = owner_repository.create_governance_proposal(
        context:,
        brand_id: brand.id,
        action: "add",
        reason: "Re-propose after the prior invitation expired",
        target_email:,
        target_display_name: "Expired add target"
      ).fetch(:proposal)

      expect(second_proposal).to include(status: "scheduled")
      expect(first_invitation.reload).to have_attributes(status: "expired", accepted_at: nil)
      expect(first_membership.reload).to have_attributes(
        status: "revoked",
        effective_from: nil,
        ended_at: first_invitation.expires_at,
        end_reason: "Owner invitation expired without acceptance",
        transition_actor_type: "system",
        transition_actor_id: first_invitation.id
      )

      OwnerGovernanceLifecycle.new.resolve!(
        second_proposal.fetch(:id),
        now: second_proposal.fetch(:notice_ends_at)
      )
      second_invitation = Identity::Infrastructure::Persistence::OwnerInvitationRecord.find_by!(
        membership_proposal_id: second_proposal.fetch(:id)
      )
      second_membership = Identity::Infrastructure::Persistence::BrandOwnerMembershipRecord.find_by!(
        owner_invitation_id: second_invitation.id
      )
      expect(second_membership).to have_attributes(
        generation: 2,
        predecessor_membership_id: first_membership.id,
        status: "invited"
      )
      expect(second_invitation.owner_identity_id).to eq(first_invitation.owner_identity_id)
    end
  end

  it "routes Brand creation and initial Owner appointment to their exact recipients" do
    created = platform_repository.create_brand(
      context: platform_context,
      name: "Notification Routing Brand",
      slug: "notification-routing-brand"
    )
    brand_id = created.dig(:brand, :id)
    root_notice = Platform::Notifications::Infrastructure::Persistence::NotificationRecord
      .find_by!(event_type: "platform.brand.created", recipient_kind: "platform_root")
    root_delivery = Platform::Notifications::Infrastructure::Persistence::EmailDeliveryRecord
      .find_by!(platform_notification_id: root_notice.id)
    cipher = Platform::Notifications::Infrastructure::PayloadCipher.new
    expect(cipher.decrypt(root_delivery.recipient_address_ciphertext)).to eq("dat.tlt.1208@gmail.com")

    appointment = platform_repository.invite_initial_owner(
      context: platform_context,
      brand_id:,
      email: "appointed-owner@example.test",
      display_name: "Appointed Owner"
    )
    appointment_event = Platform::Administration::Infrastructure::Persistence::EventRecord
      .find_by!(action: "platform.owner.initial_invitation_created")
    notices = Platform::Notifications::Infrastructure::Persistence::NotificationRecord.where(
      source_event_key: "platform-event:#{appointment_event.id}"
    )
    expect(notices.pluck(:recipient_kind)).to contain_exactly("owner", "platform_root")
    addresses = Platform::Notifications::Infrastructure::Persistence::EmailDeliveryRecord
      .where(platform_notification_id: notices.select(:id))
      .map { |delivery| cipher.decrypt(delivery.recipient_address_ciphertext) }
    expect(addresses).to contain_exactly(
      "appointed-owner@example.test",
      "dat.tlt.1208@gmail.com"
    )
    expect(appointment.fetch(:delivery_token)).to be_present
  end

  it "atomically rotates a pending Owner invitation token and supersedes its unsent email" do
    brand = create(:brand_record)
    issued = platform_repository.invite_initial_owner(
      context: platform_context,
      brand_id: brand.id,
      email: "rotated-owner@example.test",
      display_name: "Rotated Owner"
    )
    invitation = Identity::Infrastructure::Persistence::OwnerInvitationRecord.find(
      issued.dig(:invitation, :id)
    )
    membership = Identity::Infrastructure::Persistence::BrandOwnerMembershipRecord.find_by!(
      owner_invitation_id: invitation.id
    )
    original_expiry = invitation.expires_at
    old_digest = invitation.token_digest

    result = platform_repository.reissue_owner_invitation_token(
      context: platform_context,
      id: invitation.id,
      brand_id: brand.id,
      owner_identity_id: invitation.owner_identity_id,
      reason: "Original one-time token was not retained",
      step_up_assurance_reference: SecureRandom.uuid
    )

    expect(result.fetch(:delivery_token)).to be_present
    expect(result.fetch(:delivery_token)).not_to eq(issued.fetch(:delivery_token))
    expect(invitation.reload).to have_attributes(
      id: invitation.id,
      token_generation: 2,
      expires_at: original_expiry,
      status: "pending"
    )
    expect(invitation.token_digest).not_to eq(old_digest)
    expect(membership.reload).to have_attributes(id: membership.id, generation: 1, status: "invited")
    notification = Platform::Notifications::Infrastructure::Persistence::NotificationRecord.find_by!(
      event_type: "owner.invitation.issued", metadata: { "event_reference" => invitation.id }
    )
    delivery = Platform::Notifications::Infrastructure::Persistence::EmailDeliveryRecord.find_by!(
      platform_notification_id: notification.id
    )
    expect(delivery).to have_attributes(status: "superseded", attempt_count: 0)
    expect(delivery.terminal_at).to be_present

    event = Platform::Administration::Infrastructure::Persistence::EventRecord.find_by!(
      action: "platform.owner.invitation_token_reissued", target_id: invitation.id
    )
    expect(event.metadata).to include(
      "invitation_id" => invitation.id,
      "membership_generation" => 1,
      "previous_token_generation" => 1,
      "new_token_generation" => 2,
      "original_expires_at" => original_expiry.iso8601
    )
    expect(event.metadata.to_json).not_to include(result.fetch(:delivery_token))

    expect(owner_authentication.call(
      operation: :invitation_options, token: issued.fetch(:delivery_token)
    )).not_to be_success
    expect(owner_authentication.call(
      operation: :invitation_options, token: result.fetch(:delivery_token)
    )).to be_success

    digest_after_first_reissue = invitation.reload.token_digest
    expect do
      platform_repository.reissue_owner_invitation_token(
        context: platform_context,
        id: invitation.id,
        brand_id: brand.id,
        owner_identity_id: invitation.owner_identity_id,
        reason: "Duplicate request",
        step_up_assurance_reference: SecureRandom.uuid
      )
    end.to raise_error(Platform::Administration::Application::Errors::Conflict)
    expect(invitation.reload).to have_attributes(
      token_generation: 2,
      token_digest: digest_after_first_reissue
    )
    expect(Platform::Administration::Infrastructure::Persistence::EventRecord.where(
      action: "platform.owner.invitation_token_reissued", target_id: invitation.id
    ).count).to eq(1)
  end

  it "rolls back token rotation when notification delivery safety storage fails" do
    brand = create(:brand_record)
    issued = platform_repository.invite_initial_owner(
      context: platform_context,
      brand_id: brand.id,
      email: "delivery-failure-owner@example.test",
      display_name: "Delivery failure Owner"
    )
    invitation = Identity::Infrastructure::Persistence::OwnerInvitationRecord.find(
      issued.dig(:invitation, :id)
    )
    original_digest = invitation.token_digest
    failing_store = instance_double(Platform::Notifications::Application::Ports::NotificationStore)
    allow(failing_store).to receive(:supersede_pending_owner_invitation_delivery)
      .and_raise(Platform::Notifications::Application::Errors::DeliveryUnavailable)
    repository = PlatformAdministrationRepository.new(notification_store: failing_store)

    expect do
      repository.reissue_owner_invitation_token(
        context: platform_context,
        id: invitation.id,
        brand_id: brand.id,
        owner_identity_id: invitation.owner_identity_id,
        reason: "Original token unavailable",
        step_up_assurance_reference: SecureRandom.uuid
      )
    end.to raise_error(Platform::Notifications::Application::Errors::DeliveryUnavailable)

    expect(invitation.reload).to have_attributes(token_digest: original_digest, token_generation: 1)
    expect(Platform::Administration::Infrastructure::Persistence::EventRecord.where(
      action: "platform.owner.invitation_token_reissued", target_id: invitation.id
    )).to be_empty
  end

  it "rejects wrong scope, expired, accepted, and revoked invitation reissue targets" do
    gateway = IdentityAdministrationComposition.gateway
    cases = %i[wrong_brand wrong_owner expired accepted revoked]

    cases.each do |state|
      brand = create(:brand_record)
      issued = platform_repository.invite_initial_owner(
        context: platform_context,
        brand_id: brand.id,
        email: "#{state}-reissue@example.test",
        display_name: "#{state} reissue"
      )
      invitation = Identity::Infrastructure::Persistence::OwnerInvitationRecord.find(
        issued.dig(:invitation, :id)
      )
      original_digest = invitation.token_digest
      now = Time.current
      invitation.update!(status: "accepted", accepted_at: now) if state == :accepted
      invitation.update!(status: "revoked", revoked_at: now) if state == :revoked
      check_at = state == :expired ? invitation.expires_at : now

      result = gateway.reissue_owner_invitation_token(
        invitation_id: invitation.id,
        expected_brand_id: state == :wrong_brand ? SecureRandom.uuid : brand.id,
        expected_owner_identity_id: state == :wrong_owner ? SecureRandom.uuid : invitation.owner_identity_id,
        token_digest: Digest::SHA256.hexdigest("replacement-#{state}"),
        now: check_at
      )

      expect(result).to be_nil
      expect(invitation.reload).to have_attributes(token_digest: original_digest, token_generation: 1)
    end
  end

  it "rejects an initial Owner token exactly at expiry and safely re-invites the same identity" do
    brand = create(:brand_record)
    email = "reinvited-initial-owner@example.test"
    first = platform_repository.invite_initial_owner(
      context: platform_context,
      brand_id: brand.id,
      email:,
      display_name: "Reinvited initial Owner"
    )
    first_invitation = Identity::Infrastructure::Persistence::OwnerInvitationRecord.find(
      first.dig(:invitation, :id)
    )
    first_membership = Identity::Infrastructure::Persistence::BrandOwnerMembershipRecord.find_by!(
      owner_invitation_id: first_invitation.id
    )
    before_expiry = first_invitation.expires_at - Rational(1, 1_000_000)
    before_authentication = Identity::Application::UseCases::OwnerAuthentication.new(
      adapter: Identity::Infrastructure::Adapters::WebauthnOwnerAuthentication.new(
        audit_log:,
        clock: -> { before_expiry }
      )
    )
    at_expiry_authentication = Identity::Application::UseCases::OwnerAuthentication.new(
      adapter: Identity::Infrastructure::Adapters::WebauthnOwnerAuthentication.new(
        audit_log:,
        clock: -> { first_invitation.expires_at }
      )
    )

    expect(before_authentication.call(
      operation: :invitation_options,
      token: first.fetch(:delivery_token)
    )).to be_success
    expect(at_expiry_authentication.call(
      operation: :invitation_options,
      token: first.fetch(:delivery_token)
    )).not_to be_success

    second_invitation = nil
    travel_to(first_invitation.expires_at, with_usec: true) do
      second = platform_repository.invite_initial_owner(
        context: platform_context,
        brand_id: brand.id,
        email:,
        display_name: "Reinvited initial Owner"
      )
      second_invitation = Identity::Infrastructure::Persistence::OwnerInvitationRecord.find(
        second.dig(:invitation, :id)
      )
      second_membership = Identity::Infrastructure::Persistence::BrandOwnerMembershipRecord.find_by!(
        owner_invitation_id: second_invitation.id
      )

      expect(first_invitation.reload).to have_attributes(status: "expired", accepted_at: nil)
      expect(first_membership.reload).to have_attributes(
        status: "revoked",
        generation: 1,
        effective_from: nil,
        ended_at: first_invitation.expires_at,
        end_reason: "Owner invitation expired without acceptance",
        transition_actor_type: "system",
        transition_actor_id: first_invitation.id
      )
      expect(second_invitation).to have_attributes(
        status: "pending",
        owner_identity_id: first_invitation.owner_identity_id
      )
      expect(second_membership).to have_attributes(
        status: "invited",
        generation: 2,
        predecessor_membership_id: first_membership.id
      )
      event = Platform::Administration::Infrastructure::Persistence::EventRecord.find_by!(
        action: "owner.invitation.expired",
        target_id: first_invitation.id
      )
      expect(event).to have_attributes(
        actor_type: "system",
        actor_id: nil,
        session_id: nil,
        outcome: "revoked",
        policy_version: "owner-invitation-lifecycle-v1"
      )
    end

    travel_to(second_invitation.expires_at, with_usec: true) do
      ReconcileOwnerGovernanceJob.perform_now
      ReconcileOwnerGovernanceJob.perform_now
    end
    expect(second_invitation.reload.status).to eq("expired")
    expect(Platform::Administration::Infrastructure::Persistence::EventRecord.where(
      action: "owner.invitation.expired",
      target_id: second_invitation.id
    ).count).to eq(1)
  end

  %w[suspended revoked].each do |blocked_status|
    it "cannot reactivate a #{blocked_status} Owner identity with a pending invitation" do
      brand = create(:brand_record)
      issued = platform_repository.invite_initial_owner(
        context: platform_context,
        brand_id: brand.id,
        email: "blocked-#{blocked_status}-invitation@example.test",
        display_name: "Blocked invitation Owner"
      )
      token = issued.fetch(:delivery_token)
      invitation = Identity::Infrastructure::Persistence::OwnerInvitationRecord.find(
        issued.dig(:invitation, :id)
      )
      owner = Identity::Infrastructure::Persistence::OwnerIdentityRecord.find(
        invitation.owner_identity_id
      )
      membership = Identity::Infrastructure::Persistence::BrandOwnerMembershipRecord.find_by!(
        owner_invitation_id: invitation.id
      )
      options = owner_authentication.call(operation: :invitation_options, token:)
      client = WebAuthn::FakeClient.new("http://localhost:5173")
      credential = client.create(
        challenge: options.payload.fetch(:public_key).fetch("challenge") {
          options.payload.fetch(:public_key).fetch(:challenge)
        },
        user_verified: true
      )
      platform_repository.update_owner_identity(
        context: platform_context,
        id: owner.id,
        status: blocked_status
      )

      result = owner_authentication.call(
        operation: :invitation_verify,
        token:,
        ceremony_id: options.payload.fetch(:ceremony_id),
        credential:,
        nickname: "Blocked factor"
      )

      expect(result).not_to be_success
      expect(owner.reload.status).to eq(blocked_status)
      expect(invitation.reload).to have_attributes(status: "pending", accepted_at: nil)
      expect(membership.reload).to have_attributes(status: "invited", effective_from: nil)
      expect(Identity::Infrastructure::Persistence::OwnerWebauthnCredentialRecord.where(
        owner_identity_id: owner.id
      )).to be_empty
      expect(owner_authentication.call(operation: :invitation_options, token:)).not_to be_success
    end
  end

  it "adds and revokes Owner factors with target-bound step-up" do
    brand = create(:brand_record)
    owner, = create_owner(brand:, suffix: "factors", credential: false)
    first_client = WebAuthn::FakeClient.new("http://localhost:5173")
    first_credential, = real_owner_credential(owner:, client: first_client)
    session, context = owner_session(owner:, credential: first_credential)

    step_options = owner_authentication.call(
      operation: :step_up_options,
      context:,
      action_code: "platform.owner.factor.manage"
    )
    expect(owner_authentication.call(
      operation: :step_up_verify,
      context:,
      ceremony_id: step_options.payload.fetch(:ceremony_id),
      credential: owner_assertion(first_client, step_options.payload.fetch(:public_key))
    )).to be_success
    factor_options = owner_authentication.call(operation: :factor_options, context:)
    second_client = WebAuthn::FakeClient.new("http://localhost:5173")
    added = owner_authentication.call(
      operation: :factor_verify,
      context:,
      ceremony_id: factor_options.payload.fetch(:ceremony_id),
      credential: second_client.create(
        challenge: factor_options.payload.fetch(:public_key).fetch("challenge") {
          factor_options.payload.fetch(:public_key).fetch(:challenge)
        },
        user_verified: true
      ),
      nickname: "Backup Owner factor"
    )
    expect(added).to be_success

    target_id = added.payload.fetch(:credential_id)
    revoke_options = owner_authentication.call(
      operation: :step_up_options,
      context:,
      action_code: "platform.owner.factor.revoke",
      target_id:
    )
    expect(owner_authentication.call(
      operation: :step_up_verify,
      context:,
      ceremony_id: revoke_options.payload.fetch(:ceremony_id),
      credential: owner_assertion(first_client, revoke_options.payload.fetch(:public_key)),
      target_id:
    )).to be_success
    expect(owner_authentication.call(
      operation: :factor_revoke,
      context:,
      credential_id: target_id,
      reason: "Backup factor lost"
    )).to be_success
    expect(session.reload.revoked_at).to be_present
  end

  it "accepts a fresh Owner assertion only for the exact privileged action and target" do
    brand = create(:brand_record)
    branch = create(:branch_record, brand: brand)
    owner, _membership, = create_owner(brand: brand, suffix: "bank-step-up", credential: false)
    client = WebAuthn::FakeClient.new("http://localhost:5173")
    credential, = real_owner_credential(owner: owner, client: client)
    _session, context = owner_session(owner: owner, credential: credential)
    action_code = "platform.owner.bank_beneficiary.configure"

    options = owner_authentication.call(
      operation: :step_up_options,
      context: context,
      action_code: action_code,
      target_id: branch.id
    )
    verified = owner_authentication.call(
      operation: :step_up_verify,
      context: context,
      ceremony_id: options.payload.fetch(:ceremony_id),
      credential: owner_assertion(client, options.payload.fetch(:public_key)),
      target_id: branch.id
    )

    expect(verified).to be_success
    expect(owner_authentication.call(
      operation: :assurance_valid,
      context: context,
      action_code: action_code,
      target_id: branch.id
    )).to be_success
    expect(owner_authentication.call(
      operation: :assurance_valid,
      context: context,
      action_code: "platform.owner.bank_beneficiary.revoke",
      target_id: branch.id
    )).not_to be_success
    expect(owner_authentication.call(
      operation: :assurance_valid,
      context: context,
      action_code: action_code,
      target_id: SecureRandom.uuid
    )).not_to be_success

    travel Rails.configuration.x.platform_auth.step_up_seconds.seconds + 1.second do
      expect(owner_authentication.call(
        operation: :assurance_valid,
        context: context,
        action_code: action_code,
        target_id: branch.id
      )).not_to be_success
    end
  end

  it "executes voluntary departure after the cooling-off period without another Owner veto" do
    brand = create(:brand_record)
    departing_owner, departing_membership, departing_credential = create_owner(
      brand:, suffix: "departing"
    )
    remaining_owner, remaining_membership, = create_owner(brand:, suffix: "remaining")
    departing_session, departing_context = owner_session(
      owner: departing_owner, credential: departing_credential
    )
    _remaining_session, = owner_session(
      owner: remaining_owner,
      credential: Identity::Infrastructure::Persistence::OwnerWebauthnCredentialRecord.where(
        owner_identity_id: remaining_owner.id
      ).first
    )

    proposal = owner_repository.create_governance_proposal(
      context: departing_context,
      brand_id: brand.id,
      action: "depart",
      reason: "Voluntary departure",
      target_membership_id: departing_membership.id
    ).fetch(:proposal)
    expect(proposal).to include(status: "scheduled", policy_version: "qualified-majority-v2")
    brand.update!(platform_status: "closed")
    OwnerGovernanceLifecycle.new.reconcile_due!(
      now: proposal.fetch(:notice_ends_at) - Rational(1, 1_000_000)
    )
    expect(departing_membership.reload).to have_attributes(status: "active")
    OwnerGovernanceLifecycle.new.reconcile_due!(now: proposal.fetch(:notice_ends_at))

    expect(departing_membership.reload).to have_attributes(status: "departed")
    expect(remaining_membership.reload).to have_attributes(status: "active")
    expect(departing_session.reload.revoked_at).to be_present
  end

  it "revokes Owner sessions after a routine suspension's notice period" do
    brand = create(:brand_record)
    proposer, proposer_membership, proposer_credential = create_owner(brand:, suffix: "proposer")
    target, target_membership, target_credential = create_owner(brand:, suffix: "target")
    target_session, = owner_session(owner: target, credential: target_credential)
    _session, context = owner_session(owner: proposer, credential: proposer_credential)

    result = owner_repository.create_governance_proposal(
      context:,
      brand_id: brand.id,
      action: "suspend",
      reason: "Security suspension",
      target_membership_id: target_membership.id
    )

    expect(result.dig(:proposal, :status)).to eq("scheduled")
    expect(target_membership.reload).to have_attributes(status: "active")
    OwnerGovernanceLifecycle.new.reconcile_due!(
      now: result.dig(:proposal, :notice_ends_at) + 1.second
    )
    expect(target_membership.reload).to have_attributes(status: "suspended")
    expect(target_session.reload.revoked_at).to be_present
    expect(proposer_membership.reload).to have_attributes(status: "active")
  end

  it "adds an equal Owner with a two-thirds threshold, abstention, and 48-hour notice" do
    brand = create(:brand_record)
    first_owner, _first_membership, first_credential = create_owner(brand:, suffix: "add-first")
    second_owner, = create_owner(brand:, suffix: "add-second")
    third_owner, = create_owner(brand:, suffix: "add-third")
    _first_session, first_context = owner_session(owner: first_owner, credential: first_credential)
    _second_session, second_context = owner_session(
      owner: second_owner,
      credential: Identity::Infrastructure::Persistence::OwnerWebauthnCredentialRecord.find_by!(
        owner_identity_id: second_owner.id
      )
    )

    created = owner_repository.create_governance_proposal(
      context: first_context,
      brand_id: brand.id,
      action: "add",
      reason: "Add another equal Owner",
      target_email: "new-equal-owner@example.test",
      target_display_name: "New Equal Owner"
    ).fetch(:proposal)
    expect(created).to include(
      status: "pending",
      approval_threshold: 2,
      eligible_membership_ids: a_collection_containing_exactly(
        anything, anything, anything
      )
    )

    fourth_owner, = create_owner(brand:, suffix: "add-later-owner")
    persisted_snapshot = Identity::Infrastructure::Persistence::OwnerMembershipProposalRecord
      .find(created.fetch(:id))
    expect(persisted_snapshot.eligible_membership_ids.length).to eq(3)
    expect(persisted_snapshot.approval_threshold).to eq(2)

    approved = owner_repository.decide_governance_proposal(
      context: second_context,
      brand_id: brand.id,
      proposal_id: created.fetch(:id),
      decision: "approve",
      reason: "Qualified majority reached"
    ).fetch(:proposal)
    expect(approved).to include(status: "scheduled", policy_version: "qualified-majority-v2")
    expect(approved.fetch(:decisions).length).to eq(2)
    expect(approved.fetch(:eligible_membership_ids).length).to eq(3)
    expect(third_owner.memberships.where(brand_id: brand.id, status: "active")).to exist
    expect(fourth_owner.memberships.where(brand_id: brand.id, status: "active")).to exist

    OwnerGovernanceLifecycle.new.reconcile_due!(now: approved.fetch(:notice_ends_at) + 1.second)
    new_owner = Identity::Infrastructure::Persistence::OwnerIdentityRecord.find_by!(
      email: "new-equal-owner@example.test"
    )
    membership = new_owner.memberships.find_by!(brand_id: brand.id)
    expect(membership).to have_attributes(
      status: "invited", governance_policy_version: "qualified-majority-v2"
    )
    expect(Identity::Infrastructure::Persistence::OwnerMembershipProposalRecord.find(created.fetch(:id)))
      .to have_attributes(status: "executed")
  end

  it "requires a two-thirds non-target threshold, Root countersign, and notice for removal" do
    brand = create(:brand_record)
    proposer, = create_owner(brand:, suffix: "remove-proposer")
    approver, = create_owner(brand:, suffix: "remove-approver")
    create_owner(brand:, suffix: "remove-abstainer")
    target, target_membership, target_credential = create_owner(brand:, suffix: "remove-target")
    target_session, = owner_session(owner: target, credential: target_credential)
    _proposer_session, proposer_context = owner_session(
      owner: proposer,
      credential: Identity::Infrastructure::Persistence::OwnerWebauthnCredentialRecord.find_by!(
        owner_identity_id: proposer.id
      )
    )
    _approver_session, approver_context = owner_session(
      owner: approver,
      credential: Identity::Infrastructure::Persistence::OwnerWebauthnCredentialRecord.find_by!(
        owner_identity_id: approver.id
      )
    )

    created = owner_repository.create_governance_proposal(
      context: proposer_context,
      brand_id: brand.id,
      action: "remove",
      reason: "Permanent removal requires independent controls",
      target_membership_id: target_membership.id
    ).fetch(:proposal)
    expect(created).to include(status: "pending", approval_threshold: 2,
      root_countersign_required: true)

    owner_repository.decide_governance_proposal(
      context: approver_context,
      brand_id: brand.id,
      proposal_id: created.fetch(:id),
      decision: "approve",
      reason: "Two-thirds Owner threshold reached"
    )
    expect(Identity::Infrastructure::Persistence::OwnerMembershipProposalRecord.find(created.fetch(:id)))
      .to have_attributes(status: "awaiting_root")

    countersigned = platform_repository.decide_owner_governance(
      context: platform_context,
      id: created.fetch(:id),
      decision: "approve",
      reason: "Independent permanence and security countersign"
    ).fetch(:proposal)
    expect(countersigned.fetch(:status)).to eq("scheduled")
    expect(target_membership.reload.status).to eq("active")

    OwnerGovernanceLifecycle.new.reconcile_due!(now: countersigned.fetch(:notice_ends_at) + 1.second)
    expect(target_membership.reload).to have_attributes(status: "revoked")
    expect(target_session.reload.revoked_at).to be_present
  end

  it "resolves a retained provisional-v1 proposal only under its unanimous v1 snapshot" do
    brand = create(:brand_record)
    proposer, proposer_membership, proposer_credential = create_owner(
      brand:, suffix: "legacy-proposer"
    )
    target, target_membership, = create_owner(brand:, suffix: "legacy-target")
    proposer_session, = owner_session(owner: proposer, credential: proposer_credential)
    policy = Identity::Infrastructure::Persistence::OwnerGovernancePolicyRecord.find_by!(
      version: "provisional-v1"
    )
    proposal = Identity::Infrastructure::Persistence::OwnerMembershipProposalRecord.create!(
      brand_id: brand.id,
      target_owner_identity_id: target.id,
      target_membership_id: target_membership.id,
      action: "remove",
      status: "pending",
      governance_policy_id: policy.id,
      policy_version: policy.version,
      eligible_membership_ids: [ proposer_membership.id ],
      approval_threshold: 1,
      decision_rule: "unanimous_non_target_owners",
      proposed_by_type: "brand_owner",
      proposed_by_id: proposer.id,
      reason: "Retained historical proposal",
      root_countersign_required: true,
      correlation_id: SecureRandom.uuid,
      expires_at: 1.day.from_now
    )
    Identity::Infrastructure::Persistence::OwnerMembershipDecisionRecord.create!(
      proposal_id: proposal.id,
      decider_type: "brand_owner",
      decider_id: proposer.id,
      decider_membership_id: proposer_membership.id,
      decision: "approve",
      reason: "Historical unanimous approval",
      authentication_session_id: proposer_session.id,
      assurance_level: "owner_session",
      decided_at: Time.current
    )

    OwnerGovernanceLifecycle.new.resolve!(proposal.id)
    expect(proposal.reload).to have_attributes(
      status: "awaiting_root",
      policy_version: "provisional-v1",
      approval_threshold: 1
    )
    result = platform_repository.decide_owner_governance(
      context: platform_context,
      id: proposal.id,
      decision: "approve",
      reason: "Historical v1 Root countersign"
    )

    expect(result.dig(:proposal, :status)).to eq("approved")
    expect(proposal.reload).to have_attributes(
      status: "approved",
      policy_version: "provisional-v1"
    )
    expect(target_membership.reload.status).to eq("revoked")
  end

  it "automatically restores an emergency suspension that misses majority review" do
    brand = create(:brand_record)
    proposer, = create_owner(brand:, suffix: "emergency-proposer")
    create_owner(brand:, suffix: "emergency-reviewer")
    target, target_membership, target_credential = create_owner(brand:, suffix: "emergency-target")
    target_session, = owner_session(owner: target, credential: target_credential)
    _proposer_session, proposer_context = owner_session(
      owner: proposer,
      credential: Identity::Infrastructure::Persistence::OwnerWebauthnCredentialRecord.find_by!(
        owner_identity_id: proposer.id
      )
    )

    created = owner_repository.create_governance_proposal(
      context: proposer_context,
      brand_id: brand.id,
      action: "emergency_suspend",
      reason: "Credible account compromise requires temporary containment",
      target_membership_id: target_membership.id
    ).fetch(:proposal)
    expect(created).to include(status: "awaiting_root", approval_threshold: 2)

    countersigned = platform_repository.decide_owner_governance(
      context: platform_context,
      id: created.fetch(:id),
      decision: "approve",
      reason: "Security evidence supports immediate temporary containment"
    ).fetch(:proposal)
    expect(countersigned.fetch(:status)).to eq("under_review")
    expect(target_membership.reload).to have_attributes(
      status: "suspended", suspension_proposal_id: created.fetch(:id)
    )
    expect(target_session.reload.revoked_at).to be_present

    OwnerGovernanceLifecycle.new.reconcile_due!(
      now: countersigned.fetch(:review_expires_at) + 1.second
    )
    expect(target_membership.reload.status).to eq("active")
    expect(Identity::Infrastructure::Persistence::OwnerMembershipProposalRecord.find(created.fetch(:id)))
      .to have_attributes(
        status: "expired",
        revalidation_result: include("result" => "emergency_review_lapsed_auto_restored")
      )
  end

  it "restores containment when an emergency-review rejection makes the majority unreachable" do
    brand = create(:brand_record)
    fixture = emergency_review_fixture(brand:, suffix: "emergency-rejection")
    proposal = fixture.fetch(:proposal)

    result = owner_repository.decide_governance_proposal(
      context: fixture.fetch(:reviewer_context),
      brand_id: brand.id,
      proposal_id: proposal.fetch(:id),
      decision: "reject",
      reason: "The independent evidence does not support continued containment"
    ).fetch(:proposal)

    expect(result.fetch(:status)).to eq("rejected")
    expect(fixture.fetch(:target_membership).reload.status).to eq("active")
    expect(fixture.fetch(:target_session).reload.revoked_at).to be_present
    expect(Identity::Infrastructure::Persistence::OwnerMembershipProposalRecord.find(proposal.fetch(:id)))
      .to have_attributes(
        revalidation_result: include("result" => "emergency_review_rejected_auto_restored")
      )
  end

  it "revalidates eligible Owner identities before ratifying emergency containment" do
    brand = create(:brand_record)
    fixture = emergency_review_fixture(brand:, suffix: "emergency-owner-revalidation")
    proposal = fixture.fetch(:proposal)
    governance_repository = IdentityAdministrationComposition.governance_repository
    governance_repository.create_decision(attributes: {
      proposal_id: proposal.fetch(:id), decider_type: "brand_owner",
      decider_id: fixture.fetch(:reviewer).id,
      decider_membership_id: fixture.fetch(:reviewer_membership).id,
      decision: "approve", reason: "Approval pending execution revalidation",
      authentication_session_id: fixture.fetch(:reviewer_session).id,
      assurance_level: "owner_session", decided_at: Time.current
    })
    fixture.fetch(:reviewer).update!(status: "suspended", suspended_at: Time.current)

    OwnerGovernanceLifecycle.new.resolve!(proposal.fetch(:id))

    expect(fixture.fetch(:target_membership).reload.status).to eq("active")
    expect(Identity::Infrastructure::Persistence::OwnerMembershipProposalRecord.find(proposal.fetch(:id)))
      .to have_attributes(
        status: "superseded",
        revalidation_result: include(
          "result" => "eligible_owner_identity_changed_auto_restored"
        )
      )
  end

  it "supersedes non-emergency proposals when a snapshotted Owner departs or is suspended" do
    %w[departed suspended].each do |changed_status|
      brand = create(:brand_record)
      proposer, = create_owner(brand:, suffix: "#{changed_status}-snapshot-proposer")
      first_approver, = create_owner(brand:, suffix: "#{changed_status}-snapshot-first")
      second_approver, = create_owner(brand:, suffix: "#{changed_status}-snapshot-second")
      _changed_owner, changed_membership, = create_owner(
        brand:, suffix: "#{changed_status}-snapshot-changed"
      )
      contexts = [ proposer, first_approver, second_approver ].map do |owner|
        _session, context = owner_session(
          owner:,
          credential: Identity::Infrastructure::Persistence::OwnerWebauthnCredentialRecord.find_by!(
            owner_identity_id: owner.id
          )
        )
        context
      end
      proposal = owner_repository.create_governance_proposal(
        context: contexts.first,
        brand_id: brand.id,
        action: "add",
        reason: "Snapshot revalidation for #{changed_status}",
        target_email: "#{changed_status}-snapshot-target@example.test",
        target_display_name: "#{changed_status.capitalize} snapshot target"
      ).fetch(:proposal)
      transition = {
        status: changed_status,
        transition_actor_type: "system",
        transition_actor_id: SecureRandom.uuid
      }
      if changed_status == "departed"
        transition.merge!(ended_at: Time.current, end_reason: "Concurrent voluntary departure")
      else
        transition.merge!(suspended_at: Time.current)
      end
      changed_membership.reload.update!(transition)

      owner_repository.decide_governance_proposal(
        context: contexts.fetch(1),
        brand_id: brand.id,
        proposal_id: proposal.fetch(:id),
        decision: "approve",
        reason: "First retained-snapshot approval"
      )
      scheduled = owner_repository.decide_governance_proposal(
        context: contexts.fetch(2),
        brand_id: brand.id,
        proposal_id: proposal.fetch(:id),
        decision: "approve",
        reason: "Threshold decision triggers revalidation"
      ).fetch(:proposal)
      expect(scheduled.fetch(:status)).to eq("scheduled")
      OwnerGovernanceLifecycle.new.resolve!(
        proposal.fetch(:id),
        now: scheduled.fetch(:notice_ends_at)
      )
      result = owner_repository.list_governance_proposals(
        context: contexts.first,
        brand_id: brand.id
      ).fetch(:proposals).find { |item| item.fetch(:id) == proposal.fetch(:id) }

      expect(result).to include(
        status: "superseded",
        revalidation_result: include("result" => "eligible_membership_changed")
      )
      expect(Identity::Infrastructure::Persistence::OwnerInvitationRecord.where(
        membership_proposal_id: proposal.fetch(:id)
      )).to be_empty
    end
  end

  it "does not let Root identity suspension veto a signed voluntary departure" do
    brand = create(:brand_record)
    departing_owner, departing_membership, departing_credential = create_owner(
      brand:, suffix: "departing-identity-change"
    )
    create_owner(brand:, suffix: "departing-identity-remaining")
    _session, context = owner_session(owner: departing_owner, credential: departing_credential)
    proposal = owner_repository.create_governance_proposal(
      context:,
      brand_id: brand.id,
      action: "depart",
      reason: "Departure pending identity revalidation",
      target_membership_id: departing_membership.id
    ).fetch(:proposal)
    platform_repository.update_owner_identity(
      context: platform_context,
      id: departing_owner.id,
      status: "suspended"
    )

    OwnerGovernanceLifecycle.new.resolve!(
      proposal.fetch(:id),
      now: proposal.fetch(:notice_ends_at) + 1.second
    )

    expect(departing_membership.reload.status).to eq("departed")
    expect(departing_owner.reload.status).to eq("suspended")
    expect(Identity::Infrastructure::Persistence::OwnerMembershipProposalRecord.find(proposal.fetch(:id)))
      .to have_attributes(
        status: "executed",
        revalidation_result: include("result" => "passed")
      )
  end

  it "refuses to restore a suspended membership whose Owner identity was revoked" do
    brand = create(:brand_record)
    proposer, = create_owner(brand:, suffix: "revoked-restore-proposer")
    target, target_membership, = create_owner(brand:, suffix: "revoked-restore-target")
    _session, proposer_context = owner_session(
      owner: proposer,
      credential: Identity::Infrastructure::Persistence::OwnerWebauthnCredentialRecord.find_by!(
        owner_identity_id: proposer.id
      )
    )
    target_membership.reload.update!(
      status: "suspended",
      suspended_at: Time.current,
      transition_actor_type: "system",
      transition_actor_id: SecureRandom.uuid
    )
    platform_repository.update_owner_identity(
      context: platform_context,
      id: target.id,
      status: "revoked"
    )

    proposal = owner_repository.create_governance_proposal(
      context: proposer_context,
      brand_id: brand.id,
      action: "restore",
      reason: "Revoked identity cannot regain a membership",
      target_membership_id: target_membership.id
    ).fetch(:proposal)

    expect(proposal).to include(
      status: "superseded",
      revalidation_result: include("result" => "target_owner_identity_changed")
    )
    expect(target_membership.reload.status).to eq("suspended")
    expect(target.reload.status).to eq("revoked")
  end

  it "does not ratify emergency containment after the target membership changes independently" do
    brand = create(:brand_record)
    fixture = emergency_review_fixture(brand:, suffix: "emergency-target-revalidation")
    proposal = fixture.fetch(:proposal)
    fixture.fetch(:target_membership).reload.update!(
      status: "active",
      transition_actor_type: "system",
      transition_actor_id: proposal.fetch(:id)
    )
    IdentityAdministrationComposition.governance_repository.create_decision(attributes: {
      proposal_id: proposal.fetch(:id), decider_type: "brand_owner",
      decider_id: fixture.fetch(:reviewer).id,
      decider_membership_id: fixture.fetch(:reviewer_membership).id,
      decision: "approve", reason: "Approval pending target revalidation",
      authentication_session_id: fixture.fetch(:reviewer_session).id,
      assurance_level: "owner_session", decided_at: Time.current
    })

    OwnerGovernanceLifecycle.new.resolve!(proposal.fetch(:id))

    expect(fixture.fetch(:target_membership).reload.status).to eq("active")
    expect(Identity::Infrastructure::Persistence::OwnerMembershipProposalRecord.find(proposal.fetch(:id)))
      .to have_attributes(
        status: "superseded",
        revalidation_result: include("result" => "target_membership_changed_target_changed")
      )
  end

  it "admits emergency-review decisions only strictly before the 72-hour deadline" do
    brand = create(:brand_record)
    before_deadline = emergency_review_fixture(brand:, suffix: "review-before-deadline")
    deadline = before_deadline.fetch(:proposal).fetch(:review_expires_at)
    travel_to(deadline - 0.000001, with_usec: true) do
      result = owner_repository.decide_governance_proposal(
        context: before_deadline.fetch(:reviewer_context),
        brand_id: brand.id,
        proposal_id: before_deadline.fetch(:proposal).fetch(:id),
        decision: "approve",
        reason: "Decision recorded immediately before the deadline"
      )
      expect(result.dig(:proposal, :status)).to eq("executed")
    end

    { "at" => 0.seconds, "after" => 1.second }.each do |position, offset|
      fixture = emergency_review_fixture(brand:, suffix: "review-#{position}-deadline")
      proposal = fixture.fetch(:proposal)
      review_deadline = proposal.fetch(:review_expires_at)
      initial_decisions = Identity::Infrastructure::Persistence::OwnerMembershipDecisionRecord
        .where(proposal_id: proposal.fetch(:id)).count
      travel_to(review_deadline + offset, with_usec: true) do
        expect do
          owner_repository.decide_governance_proposal(
            context: fixture.fetch(:reviewer_context),
            brand_id: brand.id,
            proposal_id: proposal.fetch(:id),
            decision: "approve",
            reason: "Late emergency-review decision"
          )
        end.to raise_error(KeyError)
      end
      expect(Identity::Infrastructure::Persistence::OwnerMembershipDecisionRecord
        .where(proposal_id: proposal.fetch(:id)).count).to eq(initial_decisions)
      expect(Identity::Infrastructure::Persistence::OwnerMembershipProposalRecord.find(proposal.fetch(:id)))
        .to have_attributes(status: "expired")
      expect(fixture.fetch(:target_membership).reload.status).to eq("active")
    end
  end

  it "requires Root to countersign restoration when Root countersigned the suspension" do
    brand = create(:brand_record)
    proposer, = create_owner(brand:, suffix: "restore-proposer")
    target, target_membership, = create_owner(brand:, suffix: "restore-target")
    _proposer_session, proposer_context = owner_session(
      owner: proposer,
      credential: Identity::Infrastructure::Persistence::OwnerWebauthnCredentialRecord.find_by!(
        owner_identity_id: proposer.id
      )
    )

    suspension = owner_repository.create_governance_proposal(
      context: proposer_context,
      brand_id: brand.id,
      action: "emergency_suspend",
      reason: "Contain compromised access",
      target_membership_id: target_membership.id
    ).fetch(:proposal)
    platform_repository.decide_owner_governance(
      context: platform_context,
      id: suspension.fetch(:id),
      decision: "approve",
      reason: "Emergency security countersign"
    )
    expect(target_membership.reload.status).to eq("suspended")

    restoration = owner_repository.create_governance_proposal(
      context: proposer_context,
      brand_id: brand.id,
      action: "restore",
      reason: "Account integrity has been restored",
      target_membership_id: target_membership.id
    ).fetch(:proposal)
    expect(restoration).to include(status: "awaiting_root", root_countersign_required: true)

    restored = platform_repository.decide_owner_governance(
      context: platform_context,
      id: restoration.fetch(:id),
      decision: "approve",
      reason: "Root confirms the security boundary is cleared"
    ).fetch(:proposal)
    expect(restored.fetch(:status)).to eq("executed")
    expect(target_membership.reload.status).to eq("active")
  end

  it "lets the proposer cancel a voluntary departure during cooling-off" do
    brand = create(:brand_record)
    departing_owner, departing_membership, departing_credential = create_owner(
      brand:, suffix: "cancel-departure"
    )
    create_owner(brand:, suffix: "cancel-departure-remaining")
    _session, context = owner_session(owner: departing_owner, credential: departing_credential)

    proposal = owner_repository.create_governance_proposal(
      context:,
      brand_id: brand.id,
      action: "depart",
      reason: "Departure request under consideration",
      target_membership_id: departing_membership.id
    ).fetch(:proposal)
    expect(proposal.fetch(:status)).to eq("scheduled")

    cancelled = owner_repository.cancel_governance_proposal(
      context:,
      brand_id: brand.id,
      proposal_id: proposal.fetch(:id),
      reason: "Decision reconsidered during the cooling-off period"
    ).fetch(:proposal)
    expect(cancelled.fetch(:status)).to eq("cancelled")
    OwnerGovernanceLifecycle.new.reconcile_due!(now: proposal.fetch(:notice_ends_at) + 1.second)
    expect(departing_membership.reload.status).to eq("active")
  end

  it "denies final-Owner departure before creating evidence for active and closed Brands" do
    brand = create(:brand_record)
    owner, membership, credential = create_owner(brand:, suffix: "final-owner")
    _session, context = owner_session(owner:, credential:)

    %w[active closed].each do |platform_status|
      brand.update!(platform_status:)
      proposal_count = Identity::Infrastructure::Persistence::OwnerMembershipProposalRecord.count
      decision_count = Identity::Infrastructure::Persistence::OwnerMembershipDecisionRecord.count
      notification_count = Platform::Notifications::Infrastructure::Persistence::NotificationRecord.count
      denied_events = Platform::Administration::Infrastructure::Persistence::EventRecord.where(
        action: "owner.governance.proposal_denied"
      )
      event_count = denied_events.count

      expect do
        owner_repository.create_governance_proposal(
          context:,
          brand_id: brand.id,
          action: "depart",
          reason: "Unsafe final Owner departure",
          target_membership_id: membership.id
        )
      end.to raise_error(
        Identity::Application::OwnerAdministrationErrors::FinalOwnerContinuityRequired,
        /retain another active Owner/
      )
      expect(Identity::Infrastructure::Persistence::OwnerMembershipProposalRecord.count)
        .to eq(proposal_count)
      expect(Identity::Infrastructure::Persistence::OwnerMembershipDecisionRecord.count)
        .to eq(decision_count)
      expect(Platform::Notifications::Infrastructure::Persistence::NotificationRecord.count)
        .to eq(notification_count)
      expect(denied_events.count).to eq(event_count + 1)
      expect(denied_events.order(:recorded_at).last).to have_attributes(
        actor_type: "brand_owner",
        actor_id: owner.id,
        target_type: "brand_owner_membership",
        target_id: membership.id,
        outcome: "denied",
        metadata: include(
          "brand_id" => brand.id,
          "action" => "depart",
          "reason_code" => "final_owner_continuity_required"
        )
      )
    end
  end

  it "expires ordinary proposals and denies cancellation at or after the immutable deadline" do
    brand = create(:brand_record)
    proposer, = create_owner(brand:, suffix: "ordinary-expiry-proposer")
    3.times { |index| create_owner(brand:, suffix: "ordinary-expiry-#{index}") }
    _session, context = owner_session(
      owner: proposer,
      credential: Identity::Infrastructure::Persistence::OwnerWebauthnCredentialRecord.find_by!(
        owner_identity_id: proposer.id
      )
    )
    proposal = owner_repository.create_governance_proposal(
      context:,
      brand_id: brand.id,
      action: "add",
      reason: "Proposal intentionally left below threshold",
      target_email: "ordinary-expiry-target@example.test",
      target_display_name: "Ordinary expiry target"
    ).fetch(:proposal)
    expect(proposal.fetch(:status)).to eq("pending")
    expect do
      owner_repository.cancel_governance_proposal(
        context:,
        brand_id: brand.id,
        proposal_id: proposal.fetch(:id),
        reason: "Cancellation is not authorized for appointment proposals"
      )
    end.to raise_error(KeyError)

    OwnerGovernanceLifecycle.new.resolve!(proposal.fetch(:id), now: proposal.fetch(:expires_at))
    expect(Identity::Infrastructure::Persistence::OwnerMembershipProposalRecord.find(proposal.fetch(:id)))
      .to have_attributes(
        status: "expired",
        revalidation_result: include("result" => "proposal_expired")
      )
    expect(Identity::Infrastructure::Persistence::OwnerInvitationRecord.where(
      membership_proposal_id: proposal.fetch(:id)
    )).to be_empty

    departure_brand = create(:brand_record)
    departing_owner, departing_membership, departing_credential = create_owner(
      brand: departure_brand, suffix: "late-cancellation"
    )
    create_owner(brand: departure_brand, suffix: "late-cancellation-remaining")
    _departure_session, departure_context = owner_session(
      owner: departing_owner, credential: departing_credential
    )
    departure = owner_repository.create_governance_proposal(
      context: departure_context,
      brand_id: departure_brand.id,
      action: "depart",
      reason: "Scheduled departure with an immutable expiry",
      target_membership_id: departing_membership.id
    ).fetch(:proposal)
    travel_to(departure.fetch(:expires_at), with_usec: true) do
      expect do
        owner_repository.cancel_governance_proposal(
          context: departure_context,
          brand_id: departure_brand.id,
          proposal_id: departure.fetch(:id),
          reason: "Too late to cancel"
        )
      end.to raise_error(KeyError)
    end
    expect(Identity::Infrastructure::Persistence::OwnerMembershipProposalRecord.find(departure.fetch(:id)))
      .to have_attributes(status: "expired", cancellation_reason: nil)
    expect(departing_membership.reload.status).to eq("active")
  end

  it "makes a Root rejection terminal and rejects Root replay without changing evidence" do
    brand = create(:brand_record)
    proposer, = create_owner(brand:, suffix: "root-reject-proposer")
    approver, = create_owner(brand:, suffix: "root-reject-approver")
    _target, target_membership, = create_owner(brand:, suffix: "root-reject-target")
    _proposer_session, proposer_context = owner_session(
      owner: proposer,
      credential: Identity::Infrastructure::Persistence::OwnerWebauthnCredentialRecord.find_by!(
        owner_identity_id: proposer.id
      )
    )
    _approver_session, approver_context = owner_session(
      owner: approver,
      credential: Identity::Infrastructure::Persistence::OwnerWebauthnCredentialRecord.find_by!(
        owner_identity_id: approver.id
      )
    )
    proposal = owner_repository.create_governance_proposal(
      context: proposer_context,
      brand_id: brand.id,
      action: "remove",
      reason: "Permanent action awaiting independent Root review",
      target_membership_id: target_membership.id
    ).fetch(:proposal)
    owner_repository.decide_governance_proposal(
      context: approver_context,
      brand_id: brand.id,
      proposal_id: proposal.fetch(:id),
      decision: "approve",
      reason: "Owner threshold reached"
    )

    rejected = platform_repository.decide_owner_governance(
      context: platform_context,
      id: proposal.fetch(:id),
      decision: "reject",
      reason: "Independent permanence review rejected"
    ).fetch(:proposal)
    expect(rejected.fetch(:status)).to eq("rejected")
    expect(target_membership.reload.status).to eq("active")
    root_decisions = Identity::Infrastructure::Persistence::OwnerMembershipDecisionRecord.where(
      proposal_id: proposal.fetch(:id), decider_type: "platform_root"
    )
    expect(root_decisions.count).to eq(1)

    expect do
      platform_repository.decide_owner_governance(
        context: platform_context,
        id: proposal.fetch(:id),
        decision: "approve",
        reason: "Attempted Root replay"
      )
    end.to raise_error(Platform::Administration::Application::Errors::NotFound)
    expect(root_decisions.reload.count).to eq(1)
    expect(root_decisions.first.decision).to eq("reject")
  end

  it "admits Root countersign only strictly before proposal expiry" do
    build_awaiting_root = lambda do |suffix|
      brand = create(:brand_record)
      proposer, = create_owner(brand:, suffix: "root-expiry-#{suffix}-proposer")
      approver, = create_owner(brand:, suffix: "root-expiry-#{suffix}-approver")
      _target, target_membership, = create_owner(
        brand:,
        suffix: "root-expiry-#{suffix}-target"
      )
      _proposer_session, proposer_context = owner_session(
        owner: proposer,
        credential: Identity::Infrastructure::Persistence::OwnerWebauthnCredentialRecord.find_by!(
          owner_identity_id: proposer.id
        )
      )
      _approver_session, approver_context = owner_session(
        owner: approver,
        credential: Identity::Infrastructure::Persistence::OwnerWebauthnCredentialRecord.find_by!(
          owner_identity_id: approver.id
        )
      )
      proposal = owner_repository.create_governance_proposal(
        context: proposer_context,
        brand_id: brand.id,
        action: "remove",
        reason: "Root countersign expiry proof",
        target_membership_id: target_membership.id
      ).fetch(:proposal)
      awaiting_root = owner_repository.decide_governance_proposal(
        context: approver_context,
        brand_id: brand.id,
        proposal_id: proposal.fetch(:id),
        decision: "approve",
        reason: "Owner threshold reached before Root expiry"
      ).fetch(:proposal)
      [ awaiting_root, target_membership ]
    end

    before_expiry, before_target = build_awaiting_root.call("before")
    travel_to(before_expiry.fetch(:expires_at) - Rational(1, 1_000_000), with_usec: true) do
      result = platform_repository.decide_owner_governance(
        context: platform_context,
        id: before_expiry.fetch(:id),
        decision: "approve",
        reason: "Strictly before expiry"
      ).fetch(:proposal)
      expect(result.fetch(:status)).to eq("executed")
    end
    expect(before_target.reload.status).to eq("revoked")

    { exact: 0.seconds, after: 1.second }.each do |suffix, offset|
      awaiting_root, target_membership = build_awaiting_root.call(suffix)
      travel_to(awaiting_root.fetch(:expires_at) + offset, with_usec: true) do
        expect do
          platform_repository.decide_owner_governance(
            context: platform_context,
            id: awaiting_root.fetch(:id),
            decision: "approve",
            reason: "Root countersign at or after expiry"
          )
        end.to raise_error(Platform::Administration::Application::Errors::Conflict)
      end
      expect(Identity::Infrastructure::Persistence::OwnerMembershipProposalRecord.find(
        awaiting_root.fetch(:id)
      )).to have_attributes(status: "expired")
      expect(target_membership.reload.status).to eq("active")
      expect(Identity::Infrastructure::Persistence::OwnerMembershipDecisionRecord.where(
        proposal_id: awaiting_root.fetch(:id),
        decider_type: "platform_root"
      )).to be_empty
      expect(Platform::Administration::Infrastructure::Persistence::EventRecord.where(
        action: "platform.owner.governance.countersigned",
        target_id: awaiting_root.fetch(:id)
      )).to be_empty
    end
  end

  it "rejects replayed decisions and overlapping active proposals without changing their first evidence" do
    brand = create(:brand_record)
    proposer, = create_owner(brand:, suffix: "replay-proposer")
    approver, = create_owner(brand:, suffix: "replay-approver")
    create_owner(brand:, suffix: "replay-third")
    create_owner(brand:, suffix: "replay-fourth")
    proposer_credential = Identity::Infrastructure::Persistence::OwnerWebauthnCredentialRecord
      .find_by!(owner_identity_id: proposer.id)
    approver_credential = Identity::Infrastructure::Persistence::OwnerWebauthnCredentialRecord
      .find_by!(owner_identity_id: approver.id)
    _proposer_session, proposer_context = owner_session(owner: proposer, credential: proposer_credential)
    _approver_session, approver_context = owner_session(owner: approver, credential: approver_credential)

    proposal = owner_repository.create_governance_proposal(
      context: proposer_context,
      brand_id: brand.id,
      action: "add",
      reason: "Immutable decision evidence",
      target_email: "replay-target@example.test",
      target_display_name: "Replay Target"
    ).fetch(:proposal)
    first_decision = owner_repository.decide_governance_proposal(
      context: approver_context,
      brand_id: brand.id,
      proposal_id: proposal.fetch(:id),
      decision: "approve",
      reason: "First durable decision"
    )
    expect(first_decision.dig(:proposal, :status)).to eq("pending")

    replay = OwnerAdministrationComposition.use_case.call(
      operation: :decide_governance_proposal,
      context: approver_context,
      input: {
        brand_id: brand.id,
        proposal_id: proposal.fetch(:id),
        decision: "reject",
        reason: "Attempted replay"
      }
    )
    expect(replay).not_to be_success
    expect(replay.error_code).to eq("conflict")
    decisions = Identity::Infrastructure::Persistence::OwnerMembershipDecisionRecord.where(
      proposal_id: proposal.fetch(:id),
      decider_id: approver.id
    )
    expect(decisions.count).to eq(1)
    expect(decisions.first).to have_attributes(decision: "approve", reason: "First durable decision")

    overlap = OwnerAdministrationComposition.use_case.call(
      operation: :create_governance_proposal,
      context: proposer_context,
      input: {
        brand_id: brand.id,
        action: "add",
        reason: "Conflicting active proposal",
        target_email: "replay-target@example.test",
        target_display_name: "Replay Target"
      }
    )
    expect(overlap).not_to be_success
    expect(overlap.error_code).to eq("conflict")
    expect(Identity::Infrastructure::Persistence::OwnerMembershipProposalRecord.where(
      brand_id: brand.id,
      target_owner_identity_id: proposal.fetch(:target_owner_identity_id)
    ).count).to eq(1)
  end

  it "updates Owner metadata and applies global identity suspension without deleting history" do
    brand = create(:brand_record)
    owner, membership, credential = create_owner(brand:, suffix: "metadata")
    session, = owner_session(owner:, credential:)

    result = platform_repository.update_owner_identity(
      context: platform_context,
      id: owner.id,
      display_name: "Updated Owner",
      status: "suspended"
    )

    expect(result.dig(:owner, :display_name)).to eq("Updated Owner")
    expect(owner.reload).to have_attributes(status: "suspended")
    expect(session.reload.revoked_at).to be_present
    expect(membership.reload).to have_attributes(status: "active")
  end

  it "notifies every active Owner and the fixed Root address during the support-access lifecycle" do
    brand = create(:brand_record)
    first_owner, _first_membership, first_credential = create_owner(brand:, suffix: "support-first")
    second_owner, = create_owner(brand:, suffix: "support-second")
    _session, owner_context = owner_session(owner: first_owner, credential: first_credential)

    requested = platform_repository.request_support_access(
      context: platform_context,
      brand_id: brand.id,
      business_justification: "Investigate an Owner-reported platform issue",
      scope: { "area" => "audit" },
      duration_minutes: 60
    )
    grant_id = requested.dig(:grant, :id)

    owner_notifications = Platform::Notifications::Infrastructure::Persistence::NotificationRecord
      .where(event_type: "platform.support.access_requested")
    expect(owner_notifications.pluck(:recipient_kind, :recipient_reference)).to contain_exactly(
      [ "owner", first_owner.id ],
      [ "owner", second_owner.id ]
    )

    owner_repository.approve_support_access(
      context: owner_context,
      brand_id: brand.id,
      id: grant_id
    )
    root_notification = Platform::Notifications::Infrastructure::Persistence::NotificationRecord
      .find_by!(event_type: "owner.support.access_approved", recipient_kind: "platform_root")
    delivery = Platform::Notifications::Infrastructure::Persistence::EmailDeliveryRecord
      .find_by!(platform_notification_id: root_notification.id)
    exact_address = Platform::Notifications::Infrastructure::PayloadCipher.new.decrypt(
      delivery.recipient_address_ciphertext
    )
    expect(exact_address).to eq("dat.tlt.1208@gmail.com")
    expect(exact_address).not_to eq(root_record.email)

    platform_repository.activate_support_access(context: platform_context, id: grant_id)
    activated = Platform::Notifications::Infrastructure::Persistence::NotificationRecord
      .where(event_type: "platform.support.access_activated")
    expect(activated.pluck(:recipient_kind, :recipient_reference)).to contain_exactly(
      [ "owner", first_owner.id ],
      [ "owner", second_owner.id ]
    )
  end

  it "suspends workforce access with effective-dated permission and session revocation" do
    branch = create(:branch_record)
    owner, _membership, credential = create_owner(brand: branch.brand, suffix: "workforce-owner")
    _owner_session, context = owner_session(owner:, credential:)
    user = create_workforce(owner_context: context, brand: branch.brand, branch:, role_code: "staff")
    session = Identity::Infrastructure::Persistence::AuthenticationSessionRecord.create!(
      user_id: user.id,
      secret_verifier_digest: "c" * 64,
      csrf_verifier_digest: "d" * 64,
      authenticated_at: Time.current,
      last_seen_at: Time.current,
      idle_expires_at: 15.minutes.from_now,
      absolute_expires_at: 8.hours.from_now
    )

    owner_repository.transition_workforce(
      context:,
      brand_id: branch.brand_id,
      user_id: user.id,
      status: "suspended",
      reason: "Employment access suspended"
    )

    expect(user.reload).to have_attributes(status: "suspended")
    expect(session.reload.revoked_at).to be_present
    expect(user.role_assignments.first.terminated_at).to be_present
    expect(user.user_employee_links.first.terminated_at).to be_present
    employee_id = user.user_employee_links.first.employee_id
    assignment = Workforce::Infrastructure::Persistence::EmployeeBranchAssignmentRecord.find_by!(
      employee_id:
    )
    expect(assignment.terminated_at).to be_present
  end

  it "cancels and expires workforce invitations without accepting either token" do
    branch = create(:branch_record)
    owner, _membership, credential = create_owner(brand: branch.brand, suffix: "invitation-owner")
    _session, context = owner_session(owner:, credential:)
    first = owner_repository.invite_workforce(
      context:, brand_id: branch.brand_id, organization_id: branch.organization_id,
      branch_id: branch.id, role_code: "staff", email: "cancelled@example.test",
      username: "cancelled-user"
    )
    invitation_id = first.dig(:invitation, :id)
    owner_repository.cancel_workforce_invitation(
      context:, brand_id: branch.brand_id, id: invitation_id, reason: "Invitation withdrawn"
    )
    expect(Workforce::Infrastructure::Persistence::AccessInvitationRecord.find(invitation_id))
      .to have_attributes(status: "revoked")

    second = owner_repository.invite_workforce(
      context:, brand_id: branch.brand_id, organization_id: branch.organization_id,
      branch_id: branch.id, role_code: "staff", email: "expired@example.test",
      username: "expired-user"
    )
    expired = Workforce::Infrastructure::Persistence::AccessInvitationRecord.find(
      second.dig(:invitation, :id)
    )
    expired.update_columns(expires_at: 1.minute.ago)
    owner_repository.list_workforce(context:, brand_id: branch.brand_id)
    expect(expired.reload).to have_attributes(status: "expired")
  end

  it "allows only the delegated Manager to invite Staff in the exact delegated scope" do
    branch = create(:branch_record)
    owner, _membership, credential = create_owner(brand: branch.brand, suffix: "delegate-owner")
    _session, owner_context = owner_session(owner:, credential:)
    manager = create_workforce(
      owner_context:, brand: branch.brand, branch:, role_code: "branch_manager"
    )
    delegation = owner_repository.create_workforce_delegation(
      context: owner_context,
      brand_id: branch.brand_id,
      organization_id: branch.organization_id,
      branch_id: branch.id,
      manager_user_id: manager.id,
      duration_hours: 24
    ).fetch(:delegation)

    result = DelegatedWorkforceInvitationProvisioning.new.call(
      context: authorization_context(manager),
      delegation_id: delegation.fetch(:id),
      email: "delegated-staff@example.test",
      username: "delegated-staff"
    )

    expect(result).to be_success
    expect(result.data.fetch(:invitation)).to include(
      role_code: "staff",
      brand_id: branch.brand_id,
      organization_id: branch.organization_id,
      branch_id: branch.id
    )
    expect(DelegatedWorkforceInvitationProvisioning.new.call(
      context: authorization_context(Identity::Infrastructure::Persistence::UserRecord.create!(
        organization_id: branch.organization_id,
        username: "other-manager",
        email: "other-manager@example.test",
        status: "active",
        password: "Secure other password 2026!"
      )),
      delegation_id: delegation.fetch(:id),
      email: "denied@example.test",
      username: "denied-staff"
    )).not_to be_success
  end

  it "issues single-use workforce recovery and revokes the previous session" do
    branch = create(:branch_record)
    owner, _membership, credential = create_owner(brand: branch.brand, suffix: "recovery-owner")
    owner_authentication_session, context = owner_session(owner:, credential:)
    user = create_workforce(owner_context: context, brand: branch.brand, branch:, role_code: "staff")
    session = Identity::Infrastructure::Persistence::AuthenticationSessionRecord.create!(
      user_id: user.id,
      secret_verifier_digest: "e" * 64,
      csrf_verifier_digest: "f" * 64,
      authenticated_at: Time.current,
      last_seen_at: Time.current,
      idle_expires_at: 15.minutes.from_now,
      absolute_expires_at: 8.hours.from_now
    )
    actor = Identity::Application::Contracts::AuthenticatedActor.new(
      user_id: user.id,
      organization_id: user.organization_id,
      session_id: session.id
    )
    business_context = Identity::Application::Contracts::TrustedAuthorizationContext
      .__send__(:issue_from_verified_actor, actor)
    business_authentication = BusinessAuthenticationComposition.service
    registration = business_authentication.call(operation: :registration_options, input: {
      context: business_context,
      branch_id: branch.id
    })
    client = WebAuthn::FakeClient.new("http://localhost:5173")
    registered = business_authentication.call(operation: :registration_verify, input: {
      context: business_context,
      branch_id: branch.id,
      ceremony_id: registration.payload.fetch(:ceremony_id),
      credential: client.create(
        challenge: registration.payload.fetch(:public_key).fetch("challenge") {
          registration.payload.fetch(:public_key).fetch(:challenge)
        },
        user_verified: true
      ),
      nickname: "Workforce recovery credential"
    })
    expect(registered).to be_success
    business_credential = Identity::Infrastructure::Persistence::BusinessWebauthnCredentialRecord
      .find(registered.payload.fetch(:credential_id))
    expect(business_authentication.call(operation: :authentication_options, input: {
      organization_id: user.organization_id,
      username: user.username,
      branch_id: branch.id
    })).to be_success

    recovery_reason = "Workforce member forgot credentials"
    recovery_intent = Identity::Application::Contracts::BusinessActionIntent.new(
      resource_type: "workforce_account_recovery",
      resource_reference: user.id,
      approval_decision: "issue",
      attributes: {
        "brand_id" => branch.brand_id,
        "user_id" => user.id,
        "reason" => recovery_reason
      }
    )
    assurance_reference = SecureRandom.uuid
    assurance_time = Time.current
    Identity::Infrastructure::Persistence::OwnerWebauthnCeremonyRecord.create!(
      owner_identity_id: owner.id,
      session_id: owner_authentication_session.id,
      purpose: "step_up",
      action_code: "platform.owner.workforce.recovery.issue",
      target_id: user.id,
      command_intent_digest: recovery_intent.digest,
      challenge: SecureRandom.urlsafe_base64(32),
      expires_at: assurance_time + 5.minutes,
      consumed_at: assurance_time - 1.second,
      outcome: "succeeded",
      assurance_consumed_at: assurance_time,
      assurance_consumption_reference: assurance_reference
    )

    issued = owner_repository.issue_workforce_recovery(
      context:, brand_id: branch.brand_id, user_id: user.id,
      reason: recovery_reason,
      owner_assurance_reference: assurance_reference,
      owner_assurance_intent_digest: recovery_intent.digest
    )
    token = issued.fetch(:delivery_token)
    expect(session.reload.revoked_at).to be_present
    expect(business_credential.reload).to have_attributes(
      revoked_at: be_present,
      revocation_reason: "workforce_recovery_issued"
    )
    invalidated_assurance = Identity::Infrastructure::Persistence::SessionMfaAssuranceRecord.find_by!(
      user_id: user.id,
      session_id: session.id
    )
    expect(invalidated_assurance).to have_attributes(
      invalidated_at: be_present,
      invalidation_reference: be_present
    )
    expect(Identity::Infrastructure::Persistence::BusinessAuthenticationEventRecord.where(
      user_id: user.id,
      action: "identity.business.webauthn.revoked_for_recovery",
      target_reference: business_credential.id,
      outcome: "revoked"
    )).to exist
    expect(business_authentication.call(operation: :authentication_options, input: {
      organization_id: user.organization_id,
      username: user.username,
      branch_id: branch.id
    })).not_to be_success

    recovered = WorkforceAccountRecovery.new.call(
      token:,
      password: "Recovered workforce password 2026!",
      password_confirmation: "Recovered workforce password 2026!"
    )

    expect(recovered).to be_success
    expect(user.reload.valid_password?("Recovered workforce password 2026!")).to be(true)
    replacement_session = Identity::Infrastructure::Persistence::AuthenticationSessionRecord.create!(
      user_id: user.id,
      secret_verifier_digest: "1" * 64,
      csrf_verifier_digest: "2" * 64,
      authenticated_at: Time.current,
      last_seen_at: Time.current,
      idle_expires_at: 15.minutes.from_now,
      absolute_expires_at: 8.hours.from_now
    )
    replacement_actor = Identity::Application::Contracts::AuthenticatedActor.new(
      user_id: user.id,
      organization_id: user.organization_id,
      session_id: replacement_session.id
    )
    replacement_context = Identity::Application::Contracts::TrustedAuthorizationContext
      .__send__(:issue_from_verified_actor, replacement_actor)
    expect(business_authentication.call(operation: :registration_options, input: {
      context: replacement_context,
      branch_id: branch.id
    })).to be_success
    expect(WorkforceAccountRecovery.new.call(
      token:,
      password: "Another workforce password 2026!",
      password_confirmation: "Another workforce password 2026!"
    )).not_to be_success
  end

  it "does not misclassify unexpected workforce recovery failures as invalid input" do
    workforce_identity = instance_double(
      Identity::Application::Ports::WorkforceIdentityAdministration
    )
    allow(workforce_identity).to receive(:complete_recovery)
      .and_raise(ActiveRecord::StatementInvalid, "database unavailable")

    expect {
      WorkforceAccountRecovery.new(workforce_identity:).call(
        token: "opaque-token",
        password: "Recovered workforce password 2026!",
        password_confirmation: "Recovered workforce password 2026!"
      )
    }.to raise_error(ActiveRecord::StatementInvalid, "database unavailable")
  end
end
