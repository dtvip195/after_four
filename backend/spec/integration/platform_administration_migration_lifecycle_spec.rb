require "json"
require "rails_helper"
require_relative "../support/disposable_migration_database"

RSpec.describe "Platform Administration migration lifecycle" do
  PLATFORM_MIGRATIONS = %w[
    20261206150000
    20261206151000
    20261206152000
    20261206153000
    20261206154000
    20261206155000
    20261206156000
  ].freeze
  REVERSIBLE_PLATFORM_MIGRATIONS = PLATFORM_MIGRATIONS.first(4).freeze
  GOVERNANCE_ACTIVATION = "20261206154000"
  EMERGENCY_REJECTION_CORRECTION = "20261206155000"
  INVITATION_EXPIRY_CORRECTION = PLATFORM_MIGRATIONS.last

  it "round-trips the reversible Platform migrations in an isolated empty database" do
    DisposableMigrationDatabase.open do |database|
      database.migrate!(target: REVERSIBLE_PLATFORM_MIGRATIONS.last)
      initial_schema = database.semantic_schema

      REVERSIBLE_PLATFORM_MIGRATIONS.reverse_each do |version|
        database.migrate_down!(version:)
      end
      expect(database.migration_versions & REVERSIBLE_PLATFORM_MIGRATIONS).to be_empty

      REVERSIBLE_PLATFORM_MIGRATIONS.each { |version| database.migrate_up!(version:) }
      expect(database.migration_versions & REVERSIBLE_PLATFORM_MIGRATIONS)
        .to eq(REVERSIBLE_PLATFORM_MIGRATIONS)
      final_schema = database.semantic_schema
      normalize_column_ordinals(initial_schema).each do |category, expected_rows|
        actual_rows = normalize_column_ordinals(final_schema).fetch(category)
        missing = expected_rows - actual_rows
        extra = actual_rows - expected_rows
        expect(actual_rows).to eq(expected_rows),
          "Schema mismatch in #{category}: missing=#{missing.first.inspect} extra=#{extra.first.inspect}"
      end
    end
  end

  it "rejects governance activation rollback atomically to preserve historical policy evidence" do
    DisposableMigrationDatabase.open do |database|
      database.migrate!
      initial_schema = database.semantic_schema
      initial_versions = database.migration_versions

      result = database.migrate_down!(version: GOVERNANCE_ACTIVATION, allow_failure: true)

      expect(result).not_to be_success
      expect(result.stderr).to include(
        "Owner governance policy activation and historical evidence cannot be rolled back safely"
      )
      expect(database.migration_versions).to eq(initial_versions)
      expect(database.semantic_schema).to eq(initial_schema)
      expect(database.query_value(<<~SQL)).to eq("qualified-majority-v2")
        SELECT version
        FROM owner_governance_policies
        WHERE status = 'approved'
      SQL
    end
  end

  it "round-trips the emergency-review rejection correction without changing other schema" do
    DisposableMigrationDatabase.open do |database|
      database.migrate!
      initial_schema = database.semantic_schema
      expect(proposal_guard(database)).to include("'rejected'")

      database.migrate_down!(version: EMERGENCY_REJECTION_CORRECTION)
      expect(proposal_guard(database)).not_to include(
        "OLD.status = 'under_review' AND NEW.status IN ('executed', 'expired', 'rejected'"
      )

      database.migrate_up!(version: EMERGENCY_REJECTION_CORRECTION)
      expect(database.semantic_schema).to eq(initial_schema)
      expect(proposal_guard(database)).to include(
        "OLD.status = 'under_review' AND NEW.status IN ('executed', 'expired', 'rejected'"
      )
    end
  end

  it "round-trips the unaccepted-invitation revocation correction without changing other schema" do
    DisposableMigrationDatabase.open do |database|
      database.migrate!
      initial_schema = database.semantic_schema
      expect(membership_lifecycle_guard(database)).to include(
        "Owner invitation expired without acceptance"
      )

      database.migrate_down!(version: INVITATION_EXPIRY_CORRECTION)
      expect(membership_lifecycle_guard(database)).not_to include(
        "Owner invitation expired without acceptance"
      )

      database.migrate_up!(version: INVITATION_EXPIRY_CORRECTION)
      expect(database.semantic_schema).to eq(initial_schema)
      expect(membership_lifecycle_guard(database)).to include(
        "Owner invitation expired without acceptance"
      )
    end
  end

  it "preserves and resolves pre-activation provisional-v1 governance evidence" do
    DisposableMigrationDatabase.open do |database|
      database.migrate!(target: REVERSIBLE_PLATFORM_MIGRATIONS.last)
      fixture = insert_legacy_governance_fixture(database)
      before_rows = legacy_core_rows(database, fixture:)

      database.migrate_up!(version: GOVERNANCE_ACTIVATION)
      database.migrate_up!(version: EMERGENCY_REJECTION_CORRECTION)
      database.migrate_up!(version: INVITATION_EXPIRY_CORRECTION)

      expect(legacy_core_rows(database, fixture:)).to eq(before_rows)
      proposal_rows = database.query_rows(<<~SQL)
        SELECT id::text, policy_version, approval_threshold::text, decision_rule,
               (correlation_id IS NOT NULL)::text
        FROM owner_membership_proposals
        WHERE id = '#{fixture.fetch(:proposal_id)}'
      SQL
      expect(proposal_rows).to contain_exactly(
        [ fixture.fetch(:proposal_id), "provisional-v1", "1", "unanimous", "true" ]
      )
      decision_rows = database.query_rows(<<~SQL)
        SELECT id::text, assurance_level, (authentication_session_id IS NULL)::text
        FROM owner_membership_decisions
        WHERE id = '#{fixture.fetch(:decision_id)}'
      SQL
      expect(decision_rows).to contain_exactly(
        [ fixture.fetch(:decision_id), "legacy_unrecorded", "true" ]
      )
      policy_rows = database.query_rows(<<~SQL)
        SELECT version, status, rules->>'policy_version'
        FROM owner_governance_policies
        ORDER BY version
      SQL
      expect(policy_rows).to contain_exactly(
        [ "provisional-v1", "retired", "provisional-v1" ],
        [ "qualified-majority-v2", "approved", "qualified-majority-v2" ]
      )

      result = database.run_rails_runner!(
        Rails.root.join("script/verify_legacy_owner_governance_resolution.rb")
      )
      evidence_line = result.stdout.lines.find do |line|
        line.start_with?("LEGACY_GOVERNANCE_EVIDENCE=")
      end
      evidence = JSON.parse(evidence_line.to_s.split("=", 2).last)
      expect(evidence).to include(
        "proposal_id" => fixture.fetch(:proposal_id),
        "policy_version" => "provisional-v1",
        "status" => "approved",
        "target_membership_status" => "revoked",
        "legacy_decision_count" => 1,
        "root_decision_count" => 1
      )
    end
  end

  def normalize_column_ordinals(schema)
    schema.merge(
      columns: schema.fetch(:columns).map { |row| row.values_at(0, *(2...row.length)) }.sort
    )
  end

  def proposal_guard(database)
    database.query_value(<<~SQL)
      SELECT pg_get_functiondef('public.platform_protect_owner_governance_proposal()'::regprocedure)
    SQL
  end

  def membership_lifecycle_guard(database)
    database.query_value(<<~SQL)
      SELECT pg_get_constraintdef(oid)
      FROM pg_constraint
      WHERE conname = 'brand_owner_memberships_lifecycle_interval'
    SQL
  end

  def insert_legacy_governance_fixture(database)
    fixture = %i[brand_id organization_id proposer_id proposer_membership_id target_id
      target_membership_id proposal_id decision_id].to_h do |name|
      [ name, SecureRandom.uuid ]
    end
    policy_id = database.query_value(
      "SELECT id::text FROM owner_governance_policies WHERE version = 'provisional-v1'"
    )
    now = Time.current.utc.iso8601(6)
    database.execute(<<~SQL)
      BEGIN;
      INSERT INTO brands (
        id, organization_id, name, slug, platform_status, platform_metadata,
        lock_version, created_at, updated_at
      ) VALUES (
        '#{fixture.fetch(:brand_id)}', '#{fixture.fetch(:organization_id)}',
        'Legacy migration Brand', 'legacy-migration-brand', 'active', '{}', 0, '#{now}', '#{now}'
      );
      INSERT INTO organizations (
        id, brand_id, name, platform_status, platform_metadata, lock_version, created_at, updated_at
      ) VALUES (
        '#{fixture.fetch(:organization_id)}', '#{fixture.fetch(:brand_id)}',
        'Legacy migration Organization', 'active', '{}', 0, '#{now}', '#{now}'
      );
      COMMIT;

      INSERT INTO owner_identities (
        id, email, display_name, webauthn_user_handle, status, activated_at,
        security_version, lock_version, created_at, updated_at
      ) VALUES
        ('#{fixture.fetch(:proposer_id)}', 'legacy-proposer@example.test', 'Legacy proposer',
         'legacy-proposer-handle', 'active', '#{now}', 1, 0, '#{now}', '#{now}'),
        ('#{fixture.fetch(:target_id)}', 'legacy-target@example.test', 'Legacy target',
         'legacy-target-handle', 'active', '#{now}', 1, 0, '#{now}', '#{now}');

      INSERT INTO brand_owner_memberships (
        id, brand_id, owner_identity_id, status, generation, effective_from,
        governance_policy_version, transition_actor_type, transition_actor_id,
        lock_version, created_at, updated_at
      ) VALUES
        ('#{fixture.fetch(:proposer_membership_id)}', '#{fixture.fetch(:brand_id)}',
         '#{fixture.fetch(:proposer_id)}', 'active', 1, '#{now}', 'provisional-v1', 'system',
         '#{fixture.fetch(:proposal_id)}', 0, '#{now}', '#{now}'),
        ('#{fixture.fetch(:target_membership_id)}', '#{fixture.fetch(:brand_id)}',
         '#{fixture.fetch(:target_id)}', 'active', 1, '#{now}', 'provisional-v1', 'system',
         '#{fixture.fetch(:proposal_id)}', 0, '#{now}', '#{now}');

      INSERT INTO owner_membership_proposals (
        id, brand_id, target_owner_identity_id, target_membership_id, action, status,
        governance_policy_id, eligible_membership_ids, proposed_by_type, proposed_by_id,
        reason, root_countersign_required, expires_at, created_at, updated_at
      ) VALUES (
        '#{fixture.fetch(:proposal_id)}', '#{fixture.fetch(:brand_id)}',
        '#{fixture.fetch(:target_id)}', '#{fixture.fetch(:target_membership_id)}',
        'remove', 'pending', '#{policy_id}', '["#{fixture.fetch(:proposer_membership_id)}"]',
        'brand_owner', '#{fixture.fetch(:proposer_id)}', 'Retained pre-v2 proposal', TRUE,
        '#{(Time.current + 1.day).utc.iso8601(6)}', '#{now}', '#{now}'
      );
      INSERT INTO owner_membership_decisions (
        id, proposal_id, decider_type, decider_id, decider_membership_id,
        decision, reason, decided_at, created_at, updated_at
      ) VALUES (
        '#{fixture.fetch(:decision_id)}', '#{fixture.fetch(:proposal_id)}', 'brand_owner',
        '#{fixture.fetch(:proposer_id)}', '#{fixture.fetch(:proposer_membership_id)}',
        'approve', 'Retained unanimous v1 approval', '#{now}', '#{now}', '#{now}'
      );
    SQL
    fixture
  end

  def legacy_core_rows(database, fixture:)
    {
      proposal: database.query_rows(<<~SQL),
        SELECT id::text, brand_id::text, target_owner_identity_id::text,
               target_membership_id::text, action, status, governance_policy_id::text,
               eligible_membership_ids::text, proposed_by_type, proposed_by_id::text,
               reason, root_countersign_required::text, expires_at::text, created_at::text
        FROM owner_membership_proposals
        WHERE id = '#{fixture.fetch(:proposal_id)}'
      SQL
      decision: database.query_rows(<<~SQL)
        SELECT id::text, proposal_id::text, decider_type, decider_id::text,
               decider_membership_id::text, decision, reason, decided_at::text, created_at::text
        FROM owner_membership_decisions
        WHERE id = '#{fixture.fetch(:decision_id)}'
      SQL
    }
  end
end
