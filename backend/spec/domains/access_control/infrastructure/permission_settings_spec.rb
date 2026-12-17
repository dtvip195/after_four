require "rails_helper"

RSpec.describe "Brand permission settings and Branch assignment" do
  let(:root_id) { SecureRandom.uuid }
  let(:brand) do
    BrandManagement::Infrastructure::Persistence::BrandRecord.create!(
      name: "AF Test Brand",
      slug: "af-test-brand-#{SecureRandom.hex(4)}",
      platform_status: "active"
    )
  end
  let(:branch_one) do
    BrandManagement::Infrastructure::Persistence::BranchRecord.create!(
      brand:,
      name: "Hội An",
      timezone_name: "Asia/Ho_Chi_Minh",
      platform_status: "active"
    )
  end
  let(:branch_two) do
    BrandManagement::Infrastructure::Persistence::BranchRecord.create!(
      brand:,
      name: "Đà Nẵng",
      timezone_name: "Asia/Ho_Chi_Minh",
      platform_status: "active"
    )
  end
  let(:owner) do
    Identity::Infrastructure::Persistence::OwnerIdentityRecord.create!(
      owner_code: "owner-access",
      email: "owner-access@example.test",
      display_name: "Access Owner",
      password: "correct horse battery staple",
      password_confirmation: "correct horse battery staple",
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
      assigned_by_id: root_id
    )
  end
  let(:context) do
    Identity::Application::Contracts::TrustedOwnerContext.__send__(
      :issue,
      owner_identity_id: owner.id,
      session_id: SecureRandom.uuid,
      security_version: owner.security_version
    )
  end
  let(:use_case) do
    AccessControl::Application::UseCases::ManagePermissionSettings.new(
      repository: AccessControl::Infrastructure::Persistence::ActiveRecordPermissionSettingsRepository.new(
        audit_log: PlatformAdministrationAuditLog.new,
        branch_onboarding: BranchOnboardingComposition.use_case,
        administration_directory: AccessControlContextDirectoryAdapter.new,
        clock: -> { Time.utc(2026, 12, 15, 9, 0, 0) }
      )
    )
  end
  let(:workforce_account) do
    Identity::Infrastructure::Persistence::UserRecord.create!(
      brand_id: brand.id,
      username: "nguyen-a",
      account_name: "Nguyễn Văn A",
      classification: "manager",
      password: "correct horse battery staple",
      password_confirmation: "correct horse battery staple",
      status: "active"
    )
  end

  def create_and_publish_profile(name:, capabilities:, report_grants: [])
    created = use_case.call(
      operation: :create_profile,
      context:,
      name:,
      description: "Explicit permissions for #{name}",
      capability_codes: capabilities,
      report_grants:
    )
    expect(created).to be_success
    profile = created.payload.fetch(:profile)
    revision = profile.fetch(:revisions).first
    published = use_case.call(
      operation: :publish_revision,
      context:,
      profile_id: profile.fetch(:id),
      revision_id: revision.fetch(:id)
    )
    expect(published).to be_success
    [ profile, published.payload.fetch(:revision) ]
  end

  it "returns metadata for every enforced capability and rejects inactive identifiers" do
    catalogue = use_case.call(operation: :catalogue, context:)

    expect(catalogue).to be_success
    entries = catalogue.payload.fetch(:capabilities).values.flatten
    expect(entries).to include(
      include(
        identifier: "pos.catalog.availability.read",
        domain: "Tình trạng bán tại POS",
        label: "Xem tình trạng bán"
      ),
      include(identifier: "workforce.employee.create"),
      include(identifier: "audit.brand.integrity")
    )
    expect(entries.map { |entry| entry.fetch(:identifier) }).not_to include(
      "workforce.staff.read", "reports.view", "reports.export"
    )

    rejected = use_case.call(
      operation: :create_profile,
      context:,
      name: "Inactive capability",
      description: "Must fail closed",
      capability_codes: [ "reports.view" ],
      report_grants: []
    )
    expect(rejected).not_to be_success
    expect(rejected.error_code).to eq("invalid_permission_settings_input")
  end

  it "publishes immutable revisions and keeps existing assignments on their selected revision" do
    profile, first_revision = create_and_publish_profile(
      name: "Quyền quản lý POS",
      capabilities: %w[pos.orders.read pos.orders.create pos.reporting.daily_close.read],
      report_grants: [
        { report_category: "sales", period_scope: "daily", branch_scope: "current_branch" }
      ]
    )
    assigned = use_case.call(
      operation: :assign_account,
      context:,
      user_id: workforce_account.id,
      branch_id: branch_one.id,
      permission_profile_revision_id: first_revision.fetch(:id)
    )
    expect(assigned).to be_success

    drafted = use_case.call(
      operation: :create_revision,
      context:,
      profile_id: profile.fetch(:id),
      name: "Quyền quản lý POS",
      description: "Adds monthly sales only after explicit publication and reassignment",
      capability_codes: %w[pos.orders.read pos.orders.create pos.reporting.daily_close.read],
      report_grants: [
        { report_category: "sales", period_scope: "daily", branch_scope: "current_branch" },
        { report_category: "sales", period_scope: "monthly", branch_scope: "current_branch" }
      ]
    )
    expect(drafted).to be_success
    second_revision = drafted.payload.fetch(:revision)
    expect(second_revision.fetch(:version)).to eq(2)

    membership = AccessControl::Infrastructure::Persistence::WorkforceBranchMembershipRecord.first
    expect(membership.permission_profile_revision_id).to eq(first_revision.fetch(:id))
    expect(second_revision.fetch(:status)).to eq("draft")
  end

  it "allows different published profiles at different Branches for the same account" do
    _manager_profile, manager_revision = create_and_publish_profile(
      name: "Quyền quản lý POS",
      capabilities: %w[pos.orders.read pos.orders.create]
    )
    _staff_profile, staff_revision = create_and_publish_profile(
      name: "Quyền nhân viên bán hàng",
      capabilities: %w[pos.orders.read]
    )

    first = use_case.call(
      operation: :assign_account,
      context:,
      user_id: workforce_account.id,
      branch_id: branch_one.id,
      permission_profile_revision_id: manager_revision.fetch(:id)
    )
    second = use_case.call(
      operation: :assign_account,
      context:,
      user_id: workforce_account.id,
      branch_id: branch_two.id,
      permission_profile_revision_id: staff_revision.fetch(:id)
    )

    expect(first).to be_success
    expect(second).to be_success
    expect(AccessControl::Infrastructure::Persistence::WorkforceBranchMembershipRecord
      .where(user_id: workforce_account.id, status: "active").count).to eq(2)
  end

  it "ends one Branch membership without disabling the account or its other membership" do
    _profile, revision = create_and_publish_profile(
      name: "Quyền nhân viên bán hàng",
      capabilities: %w[pos.orders.read]
    )
    [ branch_one, branch_two ].each do |branch|
      expect(use_case.call(
        operation: :assign_account,
        context:,
        user_id: workforce_account.id,
        branch_id: branch.id,
        permission_profile_revision_id: revision.fetch(:id)
      )).to be_success
    end
    first_membership = AccessControl::Infrastructure::Persistence::WorkforceBranchMembershipRecord
      .find_by!(user_id: workforce_account.id, branch_id: branch_one.id)

    ended = use_case.call(
      operation: :end_assignment,
      context:,
      membership_id: first_membership.id,
      reason: "No longer scheduled at Hội An"
    )

    expect(ended).to be_success
    expect(workforce_account.reload.status).to eq("active")
    expect(AccessControl::Infrastructure::Persistence::WorkforceBranchMembershipRecord
      .where(user_id: workforce_account.id, status: "active").pluck(:branch_id)).to eq([ branch_two.id ])
  end

  it "rejects a profile revision from another Brand at both application and database boundaries" do
    other_brand = BrandManagement::Infrastructure::Persistence::BrandRecord.create!(
      name: "Other Brand",
      slug: "other-brand-#{SecureRandom.hex(4)}",
      platform_status: "active"
    )
    other_profile = AccessControl::Infrastructure::Persistence::PermissionProfileRecord.create!(
      brand_id: other_brand.id,
      name: "Foreign profile",
      description: "Must never cross Brand boundaries",
      status: "active"
    )
    other_revision = AccessControl::Infrastructure::Persistence::PermissionProfileRevisionRecord.create!(
      permission_profile: other_profile,
      brand_id: other_brand.id,
      version: 1,
      status: "published",
      created_by_owner_identity_id: owner.id,
      published_at: Time.current
    )

    result = use_case.call(
      operation: :assign_account,
      context:,
      user_id: workforce_account.id,
      branch_id: branch_one.id,
      permission_profile_revision_id: other_revision.id
    )
    expect(result).not_to be_success

    expect do
      AccessControl::Infrastructure::Persistence::WorkforceBranchMembershipRecord.create!(
        user_id: workforce_account.id,
        brand_id: brand.id,
        branch_id: branch_one.id,
        permission_profile_revision_id: other_revision.id,
        status: "active",
        assigned_at: Time.current,
        assigned_by_owner_identity_id: owner.id
      )
    end.to raise_error(ActiveRecord::InvalidForeignKey)
  end

  it "enforces at most one authoritative Brand assignment per Owner in PostgreSQL" do
    other_brand = BrandManagement::Infrastructure::Persistence::BrandRecord.create!(
      name: "Second Brand",
      slug: "second-brand-#{SecureRandom.hex(4)}",
      platform_status: "active"
    )

    expect do
      Identity::Infrastructure::Persistence::OwnerBrandAssignmentRecord.create!(
        owner_identity: owner,
        brand_id: other_brand.id,
        status: "active",
        assigned_at: Time.current,
        assigned_by_type: "system_migration",
        assigned_by_id: root_id
      )
    end.to raise_error(ActiveRecord::RecordNotUnique)
  end

  it "rolls back a Branch assignment when its required audit event cannot be persisted" do
    _profile, revision = create_and_publish_profile(
      name: "Audited assignment",
      capabilities: %w[pos.orders.read]
    )
    failing_audit_log = Object.new
    def failing_audit_log.append!(**)
      raise ActiveRecord::StatementInvalid, "audit write failed"
    end
    failing_use_case = AccessControl::Application::UseCases::ManagePermissionSettings.new(
      repository: AccessControl::Infrastructure::Persistence::ActiveRecordPermissionSettingsRepository.new(
        audit_log: failing_audit_log,
        branch_onboarding: BranchOnboardingComposition.use_case,
        administration_directory: AccessControlContextDirectoryAdapter.new
      )
    )

    result = failing_use_case.call(
      operation: :assign_account,
      context:,
      user_id: workforce_account.id,
      branch_id: branch_one.id,
      permission_profile_revision_id: revision.fetch(:id)
    )

    expect(result).not_to be_success
    expect(AccessControl::Infrastructure::Persistence::WorkforceBranchMembershipRecord.where(
      user_id: workforce_account.id,
      branch_id: branch_one.id
    )).not_to exist
  end
end
