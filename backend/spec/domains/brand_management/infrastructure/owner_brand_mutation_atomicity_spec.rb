require "rails_helper"

RSpec.describe "Owner Brand mutation audit atomicity" do
  let(:brand) do
    BrandManagement::Infrastructure::Persistence::BrandRecord.create!(
      name: "Atomic Brand",
      slug: "atomic-brand-#{SecureRandom.hex(4)}",
      platform_status: "active"
    )
  end
  let(:owner) do
    Identity::Infrastructure::Persistence::OwnerIdentityRecord.create!(
      owner_code: "atomic.owner",
      display_name: "Atomic Owner",
      password: "owner correct horse battery staple",
      password_confirmation: "owner correct horse battery staple",
      password_changed_at: Time.current,
      status: "active",
      activated_at: Time.current
    )
  end
  let!(:owner_assignment) do
    Identity::Infrastructure::Persistence::OwnerBrandAssignmentRecord.create!(
      owner_identity: owner,
      brand_id: brand.id,
      status: "active",
      assigned_at: Time.current,
      assigned_by_type: "system_migration",
      assigned_by_id: SecureRandom.uuid
    )
  end
  let(:failing_audit_log) do
    Object.new.tap do |audit_log|
      def audit_log.append!(**)
        raise ActiveRecord::StatementInvalid, "audit write failed"
      end
    end
  end
  let(:branch_repository) do
    build_branch_service(audit_log: failing_audit_log)
  end
  let(:brand_directory) { IdentityAdministrationComposition.brand_directory }
  let(:account_repository) do
    Identity::Infrastructure::Persistence::ActiveRecordOwnerWorkforceAccounts.new(
      audit_log: failing_audit_log,
      brand_directory:
    )
  end

  def branch_input(name: "Atomic Branch")
    { name:, timezone_name: "Asia/Tokyo" }
  end

  def account_input(account_id: "atomic.staff")
    {
      account_id:,
      account_name: "Atomic Staff",
      classification: "staff",
      password: "staff correct horse battery staple"
    }
  end

  def call_repository(repository, operation:, input:)
    if repository.is_a?(BrandManagement::Application::UseCases::ManageOwnerBrand)
      context = BrandManagement::Application::Contracts::TrustedOwnerScope.__send__(
        :issue, owner_identity_id: owner.id, brand_id: brand.id
      )
      result = repository.call(operation:, context:, **input)
      return result.payload if result.success?

      return nil
    end

    repository.call(
      operation:,
      owner_identity_id: owner.id,
      brand_id: brand.id,
      input:
    )
  end

  def build_branch_service(audit_log:)
    BrandManagement::Application::UseCases::ManageOwnerBrand.new(
      repository: BrandManagement::Infrastructure::Persistence::ActiveRecordOwnerBrandDirectory.new,
      unit_of_work: BrandManagement::Infrastructure::Persistence::ActiveRecordUnitOfWork.new,
      onboarding_registrar: OwnerBranchOnboardingRegistrar.new,
      audit_log:
    )
  end

  it "rolls back Branch creation when the audit event fails" do
    expect {
      expect(call_repository(
        branch_repository,
        operation: :create_branch,
        input: branch_input
      )).to be_nil
    }.not_to change(BrandManagement::Infrastructure::Persistence::BranchRecord, :count)

    expect(brand.reload).to be_persisted
  end

  it "rolls back a Branch status transition when the audit event fails" do
    branch = call_repository(
      build_branch_service(audit_log: PlatformAdministrationAuditLog.new),
      operation: :create_branch,
      input: branch_input(name: "Existing Branch")
    ).fetch(:branch)

    expect(call_repository(
      branch_repository,
      operation: :transition_branch,
      input: { id: branch.fetch(:id), status: "active" }
    )).to be_nil
    expect(BrandManagement::Infrastructure::Persistence::BranchRecord.find(branch.fetch(:id)))
      .to have_attributes(platform_status: "suspended")
  end

  it "rolls back workforce account creation when the audit event fails" do
    expect {
      expect(call_repository(
        account_repository,
        operation: :create_account,
        input: account_input
      )).to be_nil
    }.not_to change(Identity::Infrastructure::Persistence::UserRecord, :count)

    expect(brand.reload).to be_persisted
  end

  it "rolls back a workforce account transition when the audit event fails" do
    user = Identity::Infrastructure::Persistence::ActiveRecordOwnerWorkforceAccounts.new(
      audit_log: PlatformAdministrationAuditLog.new,
      brand_directory:
    ).call(
      operation: :create_account,
      owner_identity_id: owner.id,
      brand_id: brand.id,
      input: account_input(account_id: "existing.staff")
    ).fetch(:account)

    expect(call_repository(
      account_repository,
      operation: :transition_account,
      input: { id: user.fetch(:id), status: "suspended" }
    )).to be_nil
    expect(Identity::Infrastructure::Persistence::UserRecord.find(user.fetch(:id)))
      .to have_attributes(status: "active", security_version: 1)
  end

  it "permanently invalidates existing Sessions when an account is suspended and reactivated" do
    repository = Identity::Infrastructure::Persistence::ActiveRecordOwnerWorkforceAccounts.new(
      audit_log: PlatformAdministrationAuditLog.new,
      brand_directory:
    )
    user_payload = repository.call(
      operation: :create_account,
      owner_identity_id: owner.id,
      brand_id: brand.id,
      input: account_input(account_id: "session.staff")
    ).fetch(:account)
    user = Identity::Infrastructure::Persistence::UserRecord.find(user_payload.fetch(:id))
    session = Identity::Infrastructure::Persistence::AuthenticationSessionRecord.create!(
      user:,
      secret_verifier_digest: "a" * 64,
      csrf_verifier_digest: "b" * 64,
      authenticated_at: Time.current,
      last_seen_at: Time.current,
      idle_expires_at: 15.minutes.from_now,
      absolute_expires_at: 8.hours.from_now
    )

    %w[suspended active].each do |status|
      expect(repository.call(
        operation: :transition_account,
        owner_identity_id: owner.id,
        brand_id: brand.id,
        input: { id: user.id, status: }
      )).to be_present
    end

    expect(user.reload.security_version).to be > session.security_version
    expect(session.reload).to have_attributes(
      revoked_at: be_present,
      revocation_reason: "account_suspended"
    )
  end
end
