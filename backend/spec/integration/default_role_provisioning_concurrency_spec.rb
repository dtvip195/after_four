require "rails_helper"
require Rails.root.join("spec/support/disposable_migration_database")

RSpec.describe "Default-role provisioning concurrency", :concurrency do
  self.use_transactional_tests = false

  it "serializes retries and creates one Manager and one Staff role" do
    DisposableMigrationDatabase.open do |database|
      database.load_structure!
      database.with_active_record_connection { exercise_concurrent_provisioning }
    end
  end

  def exercise_concurrent_provisioning
    root = Identity::Infrastructure::Persistence::PlatformRootIdentityRecord.create!(
      singleton_key: 1,
      email: "root-role-concurrency@example.test",
      display_name: "Root role concurrency",
      webauthn_user_handle: SecureRandom.urlsafe_base64(32),
      status: "active",
      activated_at: Time.current
    )
    brand = BrandManagement::Infrastructure::Persistence::BrandRecord.create!(
      name: "Concurrent Default Roles",
      slug: "concurrent-default-roles",
      platform_status: "active"
    )
    start = Queue.new
    workers = 2.times.map do
      Thread.new do
        ActiveRecord::Base.connection_pool.with_connection do
          start.pop
          AccessControl::Infrastructure::Persistence::ActiveRecordDefaultRoleRepository.new(
            brand_lock: AccessControlContextDirectoryAdapter.new
          ).provision(
            brand_id: brand.id,
            created_by_platform_root_identity_id: root.id,
            roles: AccessControl::Domain::RoleCatalogue.default_roles
          )
        end
      end
    end
    2.times { start << true }
    results = workers.map(&:value)

    expect(results.uniq.length).to eq(1)
    profiles = AccessControl::Infrastructure::Persistence::PermissionProfileRecord.where(
      brand_id: brand.id
    )
    expect(profiles.count).to eq(2)
    expect(profiles.pluck(:system_key)).to contain_exactly("staff", "manager")
    expect(AccessControl::Infrastructure::Persistence::PermissionProfileRevisionRecord.where(
      brand_id: brand.id
    ).count).to eq(2)
  ensure
    workers&.each(&:join)
  end
end
