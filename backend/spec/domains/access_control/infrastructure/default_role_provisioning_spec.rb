require "rails_helper"

RSpec.describe AccessControl::Infrastructure::Persistence::ActiveRecordDefaultRoleRepository do
  let(:root) do
    Identity::Infrastructure::Persistence::PlatformRootIdentityRecord.create!(
      singleton_key: 1,
      email: "root-role-provisioning@example.test",
      display_name: "Root role provisioning",
      webauthn_user_handle: SecureRandom.urlsafe_base64(32),
      status: "active",
      activated_at: Time.current
    )
  end
  let(:brand) do
    BrandManagement::Infrastructure::Persistence::BrandRecord.create!(
      name: "Default Role Brand",
      slug: "default-role-brand-#{SecureRandom.hex(4)}",
      platform_status: "active"
    )
  end
  subject(:repository) do
    described_class.new(
      brand_lock: AccessControlContextDirectoryAdapter.new,
      clock: -> { Time.utc(2026, 12, 17, 4, 0, 0) }
    )
  end

  it "creates exactly the two canonical roles and remains idempotent" do
    first = repository.provision(
      brand_id: brand.id,
      created_by_platform_root_identity_id: root.id,
      roles: AccessControl::Domain::RoleCatalogue.default_roles
    )
    second = repository.provision(
      brand_id: brand.id,
      created_by_platform_root_identity_id: root.id,
      roles: AccessControl::Domain::RoleCatalogue.default_roles
    )

    expect(second).to eq(first)
    profiles = described_class::Profile.where(brand_id: brand.id).order(:system_key)
    expect(profiles.pluck(:system_key, :name)).to eq([
      [ "manager", "Quản lý" ],
      [ "staff", "Nhân viên" ]
    ])
    expect(profiles.where(system_key: "owner")).not_to exist

    staff = profiles.find_by!(system_key: "staff").revisions.find_by!(version: 1)
    manager = profiles.find_by!(system_key: "manager").revisions.find_by!(version: 1)
    expect(manager).to have_attributes(
      status: "published",
      parent_permission_profile_revision_id: staff.id,
      created_by_owner_identity_id: nil,
      created_by_platform_root_identity_id: root.id
    )
    expect(manager.permission_grants.pluck(:capability_code))
      .not_to include("pos.orders.create")
    expect(staff.permission_grants.pluck(:capability_code))
      .to include("pos.orders.create")
  end

  it "enforces parent-revision Brand isolation in PostgreSQL" do
    other_brand = BrandManagement::Infrastructure::Persistence::BrandRecord.create!(
      name: "Other Default Role Brand",
      slug: "other-default-role-brand-#{SecureRandom.hex(4)}",
      platform_status: "active"
    )
    [ brand, other_brand ].each do |target|
      repository.provision(
        brand_id: target.id,
        created_by_platform_root_identity_id: root.id,
        roles: AccessControl::Domain::RoleCatalogue.default_roles
      )
    end
    manager = described_class::Profile.find_by!(brand_id: brand.id, system_key: "manager")
      .revisions.find_by!(version: 1)
    foreign_staff = described_class::Profile.find_by!(brand_id: other_brand.id, system_key: "staff")
      .revisions.find_by!(version: 1)

    expect do
      manager.update_column(:parent_permission_profile_revision_id, foreign_staff.id)
    end.to raise_error(ActiveRecord::InvalidForeignKey)
  end

  it "keeps system roles out of Owner-editable revision and archive workflows" do
    repository.provision(
      brand_id: brand.id,
      created_by_platform_root_identity_id: root.id,
      roles: AccessControl::Domain::RoleCatalogue.default_roles
    )
    manager = described_class::Profile.find_by!(brand_id: brand.id, system_key: "manager")
    owner = Identity::Infrastructure::Persistence::OwnerIdentityRecord.create!(
      owner_code: "owner-system-role-protection",
      display_name: "Owner System Role Protection",
      status: "active"
    )
    settings = AccessControl::Infrastructure::Persistence::ActiveRecordPermissionSettingsRepository.new(
      audit_log: Object.new,
      branch_onboarding: Object.new,
      administration_directory: AccessControlContextDirectoryAdapter.new
    )

    expect(settings.create_revision(
      owner_identity_id: owner.id,
      brand_id: brand.id,
      profile_id: manager.id,
      name: "Quản lý đã sửa",
      description: "Không được phép",
      capability_codes: [ "pos.orders.read" ],
      report_grants: []
    )).to be_nil
    expect(settings.archive_profile(
      owner_identity_id: owner.id,
      brand_id: brand.id,
      profile_id: manager.id
    )).to be(false)
  end
end
