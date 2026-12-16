require "rails_helper"
require Rails.root.join("spec/support/disposable_migration_database")

RSpec.describe "Populated Permission Profile authority migration" do
  self.use_transactional_tests = false

  PRE_MIGRATION_VERSION = "20261216160000"
  MIGRATION_VERSION = "20261216170000"

  STAFF_CAPABILITIES = %w[
    pos.catalog.menu.read
    pos.catalog.availability.read
    pos.orders.read
    pos.orders.create
    pos.orders.update
    pos.orders.confirm
    pos.orders.hold
    pos.orders.exceptions.read
    pos.orders.cancel
    pos.payments.read
    pos.payments.cash.confirm
    pos.payments.evidence.submit
    pos.cash.sessions.read
    pos.cash.sessions.open
    pos.cash.sessions.count
    pos.cash.sessions.handover
    pos.cash.movements.execute
    pos.preparation.dispatch.read
    pos.preparation.work.read
    pos.preparation.work.execute
    pos.preparation.handoff.read
    pos.preparation.handoff.execute
    pos.print_jobs.read
    pos.print_jobs.execute
    pos.preparation.remakes.read
    pos.preparation.remakes.request
    pos.preparation.remakes.execute
    pos.inventory.read
    pos.inventory.record
    pos.customers.read
    pos.customers.register
    pos.customers.associate
    pos.customers.service
    pos.loyalty.read
    pos.loyalty.redeem
  ].freeze

  MANAGER_CAPABILITIES = %w[
    pos.catalog.menu.read
    pos.catalog.availability.read
    pos.catalog.availability.manage
    pos.orders.read
    pos.orders.create
    pos.orders.update
    pos.orders.confirm
    pos.orders.hold
    pos.orders.exceptions.read
    pos.orders.cancel
    pos.orders.cancel.approve
    pos.orders.exceptions.close
    pos.payments.read
    pos.payments.cash.confirm
    pos.payments.evidence.submit
    pos.payments.bank.observe
    pos.payments.review.read
    pos.payments.reconciliation.approve
    pos.payments.refund.request
    pos.payments.refund.approve
    pos.payments.refund.execute
    pos.cash.sessions.read
    pos.cash.sessions.open
    pos.cash.sessions.count
    pos.cash.sessions.handover
    pos.cash.sessions.close
    pos.cash.sessions.force_close
    pos.cash.discrepancies.dispose
    pos.cash.movements.authorize
    pos.cash.movements.execute
    pos.preparation.dispatch.read
    pos.preparation.dispatch.recover
    pos.preparation.dispatch.retry
    pos.preparation.work.read
    pos.preparation.work.execute
    pos.preparation.handoff.read
    pos.preparation.handoff.execute
    pos.print_jobs.read
    pos.print_jobs.execute
    pos.preparation.remakes.read
    pos.preparation.remakes.request
    pos.preparation.remakes.approve
    pos.preparation.remakes.execute
    pos.reporting.daily_close.read
    pos.reporting.daily_close.prepare
    pos.reporting.daily_close.finalize
    pos.inventory.read
    pos.inventory.record
    pos.inventory.manage
    pos.inventory.approve
    pos.inventory.cost.read
    pos.customers.read
    pos.customers.register
    pos.customers.associate
    pos.customers.service
    pos.customers.manage
    pos.loyalty.read
    pos.loyalty.redeem
    pos.loyalty.adjust.request
    pos.loyalty.adjust.approve
  ].freeze

  it "preserves exact legacy authority without broadening access and archives all source evidence" do
    DisposableMigrationDatabase.open do |database|
      database.migrate!(target: PRE_MIGRATION_VERSION)
      fixture = seed_populated_legacy_authority(database)

      database.migrate_up!(version: MIGRATION_VERSION)

      expect(database.query_value("SELECT count(*) FROM legacy_role_assignments")).to eq("8")
      expect(database.query_value("SELECT count(*) FROM workforce_branch_memberships")).to eq("3")
      expect(membership_ids(database)).to contain_exactly(
        fixture.fetch(:manager_role_id),
        fixture.fetch(:staff_role_id),
        fixture.fetch(:second_brand_role_id)
      )
      expect(database.query_value(<<~SQL)).to eq("suspended")
        SELECT status FROM workforce_branch_memberships
        WHERE id = '#{fixture.fetch(:staff_role_id)}'
      SQL

      expect(profile_capabilities(database, fixture.fetch(:first_brand_id), "Legacy Staff"))
        .to eq(STAFF_CAPABILITIES.sort)
      expect(profile_capabilities(database, fixture.fetch(:first_brand_id), "Legacy Branch Manager"))
        .to eq(MANAGER_CAPABILITIES.sort)
      expect(profile_capabilities(database, fixture.fetch(:second_brand_id), "Legacy Staff"))
        .to eq(STAFF_CAPABILITIES.sort)
      expect(profile_capabilities(database, fixture.fetch(:second_brand_id), "Legacy Branch Manager"))
        .to be_empty

      invitation = database.execute(<<~SQL).first
        SELECT classification, permission_profile_revision_id
        FROM workforce_access_invitations
        WHERE id = '#{fixture.fetch(:invitation_id)}'
      SQL
      expect(invitation.fetch("classification")).to eq("staff")
      expect(invitation.fetch("permission_profile_revision_id")).not_to be_nil
      expect(database.query_value(<<~SQL)).to eq("1")
        SELECT count(*) FROM workforce_invitation_delegations
        WHERE id = '#{fixture.fetch(:delegation_id)}'
          AND permission_profile_revision_id IS NOT NULL
      SQL

      expect(exception_codes(database)).to include(
        "conflicting_active_assignments",
        "inactive_workforce_account",
        "invalid_brand_branch_scope",
        "missing_active_owner_assignment"
      )
      expect(database.query_value(<<~SQL)).to eq("0")
        SELECT count(*)
        FROM workforce_branch_memberships
        WHERE id IN (
          '#{fixture.fetch(:duplicate_manager_role_id)}',
          '#{fixture.fetch(:duplicate_staff_role_id)}',
          '#{fixture.fetch(:inactive_role_id)}',
          '#{fixture.fetch(:invalid_scope_role_id)}',
          '#{fixture.fetch(:ownerless_role_id)}'
        )
      SQL
      expect(database.query_value(<<~SQL)).to eq("1")
        SELECT count(*) FROM users
        WHERE id = '#{fixture.fetch(:unassigned_user_id)}'
          AND NOT EXISTS (
            SELECT 1 FROM workforce_branch_memberships
            WHERE user_id = '#{fixture.fetch(:unassigned_user_id)}'
          )
      SQL

      expect(database.query_value("SELECT to_regclass('public.business_webauthn_credentials')"))
        .to be_nil
      expect(database.query_value("SELECT to_regclass('public.legacy_business_webauthn_credentials')"))
        .to eq("legacy_business_webauthn_credentials")
      expect do
        database.execute(<<~SQL)
          UPDATE legacy_role_assignments SET role_code = 'staff'
          WHERE id = '#{fixture.fetch(:manager_role_id)}'
        SQL
      end.to raise_error(PG::CheckViolation, /immutable/i)
    end
  end

  private

  def seed_populated_legacy_authority(database)
    ids = Hash.new { |hash, key| hash[key] = SecureRandom.uuid }
    now = Time.current

    %i[first second ownerless].each do |prefix|
      database.execute(<<~SQL, [ ids["#{prefix}_brand_id".to_sym], "legacy-#{prefix}-#{ids["#{prefix}_brand_id".to_sym].delete('-')}" ])
        INSERT INTO brands (id, name, slug, created_at, updated_at)
        VALUES ($1, '#{prefix.to_s.capitalize} Brand', $2, CURRENT_TIMESTAMP, CURRENT_TIMESTAMP)
      SQL
      database.execute(<<~SQL, [ ids["#{prefix}_branch_id".to_sym], ids["#{prefix}_brand_id".to_sym] ])
        INSERT INTO branches (id, brand_id, name, timezone_name, created_at, updated_at)
        VALUES ($1, $2, '#{prefix.to_s.capitalize} Branch', 'UTC', CURRENT_TIMESTAMP, CURRENT_TIMESTAMP)
      SQL
      next if prefix == :ownerless

      database.execute(<<~SQL, [ ids["#{prefix}_owner_id".to_sym] ])
        INSERT INTO owner_identities (
          id, email, display_name, status, activated_at, owner_code, created_at, updated_at
        ) VALUES (
          $1, '#{prefix}-owner@example.test', '#{prefix.to_s.capitalize} Owner', 'active',
          CURRENT_TIMESTAMP, '#{prefix}-owner', CURRENT_TIMESTAMP, CURRENT_TIMESTAMP
        )
      SQL
      database.execute(<<~SQL, [ ids["#{prefix}_owner_id".to_sym], ids["#{prefix}_brand_id".to_sym], ids["#{prefix}_owner_assignment_id".to_sym] ])
        INSERT INTO owner_assignment_history (
          id, owner_identity_id, brand_id, status, generation, effective_from,
          governance_policy_version, transition_actor_type, transition_actor_id,
          created_at, updated_at
        ) VALUES (
          $3, $1, $2, 'active', 1, CURRENT_TIMESTAMP, 'qualified-majority-v2',
          'system', '00000000-0000-0000-0000-000000000001',
          CURRENT_TIMESTAMP, CURRENT_TIMESTAMP
        );
      SQL
      database.execute(<<~SQL, [ ids["#{prefix}_owner_id".to_sym], ids["#{prefix}_brand_id".to_sym], ids["#{prefix}_owner_assignment_id".to_sym] ])
        INSERT INTO owner_brand_assignments (
          id, owner_identity_id, brand_id, status, assigned_at, assigned_by_type,
          assigned_by_id, created_at, updated_at
        ) VALUES (
          $3, $1, $2, 'active', CURRENT_TIMESTAMP, 'system_migration',
          '00000000-0000-0000-0000-000000000001', CURRENT_TIMESTAMP, CURRENT_TIMESTAMP
        )
      SQL
    end

    user_specs = [
      [ :manager_user_id, :first_brand_id, "manager", "active" ],
      [ :staff_user_id, :first_brand_id, "staff", "suspended" ],
      [ :second_brand_user_id, :second_brand_id, "second-staff", "active" ],
      [ :duplicate_user_id, :first_brand_id, "duplicate", "active" ],
      [ :inactive_user_id, :first_brand_id, "inactive", "deactivated" ],
      [ :invalid_scope_user_id, :first_brand_id, "invalid-scope", "active" ],
      [ :ownerless_user_id, :ownerless_brand_id, "ownerless", "active" ],
      [ :unassigned_user_id, :first_brand_id, "unassigned", "active" ]
    ]
    user_specs.each do |user_key, brand_key, username, status|
      database.execute(<<~SQL, [ ids[user_key], ids[brand_key], username, status ])
        INSERT INTO users (
          id, brand_id, username, account_name, classification, status, created_at, updated_at
        ) VALUES ($1, $2, $3, $3, 'staff', $4, CURRENT_TIMESTAMP, CURRENT_TIMESTAMP)
      SQL
    end

    role_specs = [
      [ :manager_role_id, :manager_user_id, :first_brand_id, :first_branch_id, "branch_manager", :first_owner_assignment_id ],
      [ :staff_role_id, :staff_user_id, :first_brand_id, :first_branch_id, "staff", :first_owner_assignment_id ],
      [ :second_brand_role_id, :second_brand_user_id, :second_brand_id, :second_branch_id, "staff", :second_owner_assignment_id ],
      [ :duplicate_manager_role_id, :duplicate_user_id, :first_brand_id, :first_branch_id, "branch_manager", :first_owner_assignment_id ],
      [ :duplicate_staff_role_id, :duplicate_user_id, :first_brand_id, :first_branch_id, "staff", :first_owner_assignment_id ],
      [ :inactive_role_id, :inactive_user_id, :first_brand_id, :first_branch_id, "staff", :first_owner_assignment_id ],
      [ :ownerless_role_id, :ownerless_user_id, :ownerless_brand_id, :ownerless_branch_id, "staff", nil ]
    ]

    database.execute(<<~SQL)
      DO $fixture$
      DECLARE exclusion_name text;
      BEGIN
        SELECT conname INTO exclusion_name
        FROM pg_constraint
        WHERE conrelid = 'public.role_assignments'::regclass AND contype = 'x';
        IF exclusion_name IS NOT NULL THEN
          EXECUTE format('ALTER TABLE public.role_assignments DROP CONSTRAINT %I', exclusion_name);
        END IF;
      END
      $fixture$
    SQL
    role_specs.each do |role_key, user_key, brand_key, branch_key, role_code, assignment_key|
      owner_assignment_id = assignment_key ? ids[assignment_key] : ids[:first_owner_assignment_id]
      database.execute(<<~SQL, [ ids[role_key], ids[user_key], ids[brand_key], ids[branch_key], role_code, SecureRandom.uuid, owner_assignment_id, now - 1.day ])
        INSERT INTO role_assignments (
          id, user_id, brand_id, branch_id, role_code, effective_from,
          owner_approval_reference, approved_by_owner_assignment_id, created_at, updated_at
        ) VALUES ($1, $2, $3, $4, $5, $8, $6, $7, CURRENT_TIMESTAMP, CURRENT_TIMESTAMP)
      SQL
    end

    database.execute(<<~SQL)
      ALTER TABLE role_assignments DISABLE TRIGGER ALL;
      INSERT INTO role_assignments (
        id, user_id, brand_id, branch_id, role_code, effective_from,
        owner_approval_reference, approved_by_owner_assignment_id, created_at, updated_at
      ) VALUES (
        '#{ids[:invalid_scope_role_id]}', '#{ids[:invalid_scope_user_id]}',
        '#{ids[:first_brand_id]}', '#{ids[:second_branch_id]}', 'staff', CURRENT_TIMESTAMP - interval '1 day',
        '#{SecureRandom.uuid}', '#{ids[:first_owner_assignment_id]}', CURRENT_TIMESTAMP, CURRENT_TIMESTAMP
      );
      ALTER TABLE role_assignments ENABLE TRIGGER ALL
    SQL

    database.execute(<<~SQL, [ ids[:invitation_id], ids[:first_brand_id], ids[:first_branch_id], ids[:first_owner_assignment_id] ])
      INSERT INTO workforce_access_invitations (
        id, brand_id, branch_id, invited_by_membership_id, role_code, email, username,
        token_digest, status, expires_at, created_at, updated_at
      ) VALUES (
        $1, $2, $3, $4, 'staff', 'pending@example.test', 'pending-user',
        '#{'a' * 64}', 'pending', CURRENT_TIMESTAMP + interval '7 days',
        CURRENT_TIMESTAMP, CURRENT_TIMESTAMP
      )
    SQL
    database.execute(<<~SQL, [ ids[:delegation_id], ids[:first_brand_id], ids[:first_branch_id], ids[:manager_user_id], ids[:first_owner_assignment_id] ])
      INSERT INTO workforce_invitation_delegations (
        id, brand_id, branch_id, manager_user_id, granted_by_membership_id,
        status, expires_at, created_at, updated_at
      ) VALUES (
        $1, $2, $3, $4, $5, 'active', CURRENT_TIMESTAMP + interval '7 days',
        CURRENT_TIMESTAMP, CURRENT_TIMESTAMP
      )
    SQL
    ids
  end

  def membership_ids(database)
    database.execute("SELECT id FROM workforce_branch_memberships ORDER BY id")
      .map { |row| row.fetch("id") }
  end

  def profile_capabilities(database, brand_id, profile_name)
    database.execute(<<~SQL).map { |row| row.fetch("capability_code") }
      SELECT grants.capability_code
      FROM permission_grants AS grants
      JOIN permission_profile_revisions AS revisions
        ON revisions.id = grants.permission_profile_revision_id
      JOIN permission_profiles AS profiles
        ON profiles.id = revisions.permission_profile_id
      WHERE profiles.brand_id = '#{brand_id}' AND profiles.name = '#{profile_name}'
      ORDER BY grants.capability_code
    SQL
  end

  def exception_codes(database)
    database.execute(<<~SQL).map { |row| row.fetch("exception_code") }
      SELECT exception_code
      FROM workforce_authority_migration_exceptions
      ORDER BY exception_code, source_record_id
    SQL
  end
end
