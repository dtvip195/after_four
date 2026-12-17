require "rails_helper"
require Rails.root.join("spec/support/disposable_migration_database")

RSpec.describe "Inherited permission authority upgrade", :b2_database do
  self.use_transactional_tests = false

  INHERITED_PRE_MIGRATION_VERSION = "20261217137000"
  INHERITED_MIGRATION_VERSION = "20261217137100"
  FUNCTION_SIGNATURE =
    "public.access_control_permission_profile_authority_is_current(varchar,uuid,uuid,uuid,uuid,varchar,uuid,timestamptz)"

  it "upgrades populated pinned child revisions without broadening inactive inheritance" do
    DisposableMigrationDatabase.open do |database|
      database.migrate!(target: INHERITED_PRE_MIGRATION_VERSION)
      evidence = seed_inherited_authority(database)

      expect(authority_current?(database, evidence)).to eq("f")
      database.migrate_up!(version: INHERITED_MIGRATION_VERSION)
      expect(authority_current?(database, evidence)).to eq("t")
      expect(public_execute(database)).to eq("f")

      database.execute(<<~SQL)
        UPDATE public.permission_profiles
           SET status = 'archived', updated_at = CURRENT_TIMESTAMP
         WHERE id = '#{evidence.fetch(:parent_profile_id)}'::uuid
      SQL
      expect(authority_current?(database, evidence)).to eq("f")
    end
  end

  private

  def seed_inherited_authority(database)
    database.with_active_record_connection do
      brand = create(:brand_record)
      branch = create(:branch_record, brand:)
      user = create(:identity_user_record, brand_id: brand.id)
      owner = Identity::Infrastructure::Persistence::OwnerIdentityRecord.create!(
        owner_code: "inherited-upgrade-#{SecureRandom.hex(6)}",
        display_name: "Inherited Upgrade Owner",
        status: "active"
      )
      parent_profile = AccessControl::Infrastructure::Persistence::PermissionProfileRecord.create!(
        brand_id: brand.id,
        name: "Parent #{SecureRandom.hex(4)}",
        description: "Disposable populated migration parent",
        status: "active"
      )
      parent_revision = AccessControl::Infrastructure::Persistence::PermissionProfileRevisionRecord.create!(
        permission_profile: parent_profile,
        brand_id: brand.id,
        version: 1,
        status: "published",
        created_by_owner_identity_id: owner.id,
        published_at: Time.current
      )
      AccessControl::Infrastructure::Persistence::PermissionGrantRecord.create!(
        permission_profile_revision: parent_revision,
        capability_code: "pos.orders.read"
      )
      child_profile = AccessControl::Infrastructure::Persistence::PermissionProfileRecord.create!(
        brand_id: brand.id,
        name: "Child #{SecureRandom.hex(4)}",
        description: "Disposable populated migration child",
        status: "active"
      )
      child_revision = AccessControl::Infrastructure::Persistence::PermissionProfileRevisionRecord.create!(
        permission_profile: child_profile,
        parent_permission_profile_revision: parent_revision,
        brand_id: brand.id,
        version: 1,
        status: "published",
        created_by_owner_identity_id: owner.id,
        published_at: Time.current
      )
      membership = AccessControl::Infrastructure::Persistence::WorkforceBranchMembershipRecord.create!(
        user_id: user.id,
        brand_id: brand.id,
        branch_id: branch.id,
        permission_profile_revision: child_revision,
        status: "active",
        assigned_at: Time.current,
        assigned_by_owner_identity_id: owner.id
      )
      secret = SecureRandom.urlsafe_base64(48)
      now = Time.current
      session = Identity::Infrastructure::Persistence::AuthenticationSessionRecord.create!(
        user:,
        secret_verifier_digest: Digest::SHA256.hexdigest(secret),
        csrf_verifier_digest: Digest::SHA256.hexdigest(SecureRandom.urlsafe_base64(32)),
        authenticated_at: now,
        last_seen_at: now,
        idle_expires_at: now + 30.minutes,
        absolute_expires_at: now + 8.hours,
        brand_id: brand.id,
        workforce_branch_membership_id: membership.id,
        security_version: user.security_version
      )
      {
        secret:,
        actor_id: user.id,
        brand_id: brand.id,
        branch_id: branch.id,
        session_id: session.id,
        membership_id: membership.id,
        parent_profile_id: parent_profile.id
      }
    end
  end

  def authority_current?(database, evidence)
    database.query_value(<<~SQL)
      SELECT public.access_control_permission_profile_authority_is_current(
        '#{evidence.fetch(:secret)}'::varchar,
        '#{evidence.fetch(:actor_id)}'::uuid,
        '#{evidence.fetch(:brand_id)}'::uuid,
        '#{evidence.fetch(:branch_id)}'::uuid,
        '#{evidence.fetch(:session_id)}'::uuid,
        'pos.orders.read'::varchar,
        '#{evidence.fetch(:membership_id)}'::uuid,
        CURRENT_TIMESTAMP
      )
    SQL
  end

  def public_execute(database)
    database.query_value(<<~SQL)
      SELECT COALESCE(bool_or(acl.grantee = 0 AND acl.privilege_type = 'EXECUTE'), false)
      FROM pg_proc AS functions
      CROSS JOIN LATERAL aclexplode(COALESCE(
        functions.proacl,
        acldefault('f', functions.proowner)
      )) AS acl
      WHERE functions.oid = '#{FUNCTION_SIGNATURE}'::regprocedure
    SQL
  end
end
