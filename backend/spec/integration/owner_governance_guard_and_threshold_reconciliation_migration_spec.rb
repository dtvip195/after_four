require "rails_helper"
require Rails.root.join("spec/support/disposable_migration_database")

RSpec.describe "Owner governance guard and threshold reconciliation migration" do
  self.use_transactional_tests = false

  PREVIOUS_VERSION = 20261216178000
  FORWARD_VERSION = "20261216179000"

  it "repairs published definitions and preserves populated evidence at the rollback boundary" do
    DisposableMigrationDatabase.open do |database|
      database.migrate!(target: PREVIOUS_VERSION)
      policies_before = governance_policies(database)
      install_pre_correction_guard(database)
      install_pre_correction_threshold_constraint(database)

      database.migrate_up!(version: FORWARD_VERSION)
      insert_populated_proposals(database)
      reject_scheduled_proposal(database)

      expect(database.query_value(<<~SQL)).to eq("rejected")
        SELECT status FROM public.owner_assignment_proposals
        WHERE reason = 'Partially completed scheduled operation'
      SQL
      expect(database.query_value(<<~SQL)).to eq("4")
        SELECT count(*) FROM public.owner_assignment_proposals
        WHERE reason LIKE 'Round 2 rollback%'
           OR reason IN (
             'Partially completed scheduled operation',
             'Live partially completed governance operation'
           )
      SQL
      expect(governance_policies(database)).to eq(policies_before)

      rollback = database.migrate!(target: PREVIOUS_VERSION, allow_failure: true)

      expect(rollback).not_to be_success
      expect(rollback.stderr).to include(
        "Owner governance reconciliation cannot be rolled back without rejecting preserved evidence"
      )
      expect(database.migration_versions).to include(FORWARD_VERSION)
      expect(database.query_value(<<~SQL)).to eq("4")
        SELECT count(*) FROM public.owner_assignment_proposals
        WHERE reason LIKE 'Round 2 rollback%'
           OR reason IN (
             'Partially completed scheduled operation',
             'Live partially completed governance operation'
           )
      SQL
      expect(database.query_value(<<~SQL)).to eq("under_review")
        SELECT status FROM public.owner_assignment_proposals
        WHERE reason = 'Live partially completed governance operation'
      SQL
      expect(governance_policies(database)).to eq(policies_before)
      expect(database.query_value(<<~SQL)).to include("legacy_eligible_assignment_evidence_ids")
        SELECT pg_get_constraintdef(oid)
        FROM pg_constraint
        WHERE conrelid = 'public.owner_assignment_proposals'::regclass
          AND conname = 'owner_assignment_proposals_threshold_valid'
      SQL
    end
  end

  it "declares the same evidence-preserving rollback boundary on an empty schema" do
    DisposableMigrationDatabase.open do |database|
      database.migrate!

      rollback = database.migrate!(target: PREVIOUS_VERSION, allow_failure: true)

      expect(rollback).not_to be_success
      expect(rollback.stderr).to include("ActiveRecord::IrreversibleMigration")
      expect(database.migration_versions).to include(FORWARD_VERSION)
    end
  end

  it "fails atomically at the bounded lock timeout and reapplies after the blocker releases" do
    DisposableMigrationDatabase.open do |database|
      database.migrate!(target: PREVIOUS_VERSION)
      migration = nil

      database.with_sql_connection do |blocking_connection|
        blocking_connection.exec("BEGIN")
        blocking_connection.exec(<<~SQL)
          LOCK TABLE public.owner_assignment_proposals IN ACCESS SHARE MODE
        SQL
        migration = database.migrate_up!(version: FORWARD_VERSION, allow_failure: true)
      ensure
        blocking_connection.exec("ROLLBACK")
      end

      expect(migration).not_to be_success
      expect(migration.stderr).to match(/lock timeout|canceling statement due to lock timeout/)
      expect(database.migration_versions).not_to include(FORWARD_VERSION)
      expect(database.query_value(<<~SQL)).to eq("f")
        SELECT EXISTS (
          SELECT 1 FROM pg_constraint
          WHERE conrelid = 'public.owner_assignment_proposals'::regclass
            AND conname = 'owner_assignment_proposals_threshold_reconciled'
        )
      SQL

      database.migrate_up!(version: FORWARD_VERSION)
      expect(database.migration_versions).to include(FORWARD_VERSION)
    end
  end

  def install_pre_correction_guard(database)
    current_definition = database.query_value(<<~SQL)
      SELECT pg_get_functiondef(
        'public.platform_protect_owner_governance_proposal()'::regprocedure
      )
    SQL
    stale_definition = current_definition.sub(
      /(OLD\.status = 'scheduled'.*?NEW\.status IN \('executed', 'approved', )'rejected',\s*/m,
      '\\1'
    )
    raise "Unable to construct the published Owner governance guard" if stale_definition == current_definition

    database.execute(stale_definition)
  end

  def install_pre_correction_threshold_constraint(database)
    database.execute(<<~SQL)
      ALTER TABLE public.owner_assignment_proposals
        DROP CONSTRAINT owner_assignment_proposals_threshold_valid;
      ALTER TABLE public.owner_assignment_proposals
        ADD CONSTRAINT owner_assignment_proposals_threshold_valid
        CHECK (
          approval_threshold >= 0
          AND approval_threshold <= jsonb_array_length(eligible_assignment_ids)
        );
    SQL
  end

  def insert_populated_proposals(database)
    database.execute(<<~SQL)
      INSERT INTO public.brands (id, name, slug, created_at, updated_at)
      VALUES (
        '10000000-0000-4000-8000-000000000001',
        'Round 2 Rollback Brand', 'round-2-rollback-brand',
        statement_timestamp(), statement_timestamp()
      );
      INSERT INTO public.owner_identities (
        id, display_name, status, owner_code, created_at, updated_at
      ) VALUES
      (
        '20000000-0000-4000-8000-000000000001',
        'Round 2 Rollback Owner', 'active', 'round-2-rollback-owner',
        statement_timestamp(), statement_timestamp()
      ),
      (
        '20000000-0000-4000-8000-000000000002',
        'Round 2 Live Operation Owner', 'active', 'round-2-live-operation-owner',
        statement_timestamp(), statement_timestamp()
      );
      INSERT INTO public.owner_assignment_proposals (
        id, brand_id, target_owner_identity_id, action, status,
        governance_policy_id, eligible_assignment_ids,
        legacy_eligible_assignment_evidence_ids,
        proposed_by_type, proposed_by_id, reason,
        expires_at, created_at, updated_at, policy_version,
        approval_threshold, decision_rule, correlation_id
      ) VALUES
      (
        '30000000-0000-4000-8000-000000000001',
        '10000000-0000-4000-8000-000000000001',
        '20000000-0000-4000-8000-000000000001',
        'remove', 'executed',
        (SELECT id FROM public.owner_governance_policies WHERE version = 'qualified-majority-v2'),
        '["40000000-0000-4000-8000-000000000001"]'::jsonb,
        '["40000000-0000-4000-8000-000000000001"]'::jsonb,
        'brand_owner', '20000000-0000-4000-8000-000000000001',
        'Round 2 rollback ordinary evidence',
        statement_timestamp() + interval '1 day', statement_timestamp(), statement_timestamp(),
        'qualified-majority-v2', 1, 'qualified_majority',
        '50000000-0000-4000-8000-000000000001'
      ),
      (
        '30000000-0000-4000-8000-000000000002',
        '10000000-0000-4000-8000-000000000001',
        '20000000-0000-4000-8000-000000000001',
        'remove', 'executed',
        (SELECT id FROM public.owner_governance_policies WHERE version = 'qualified-majority-v2'),
        '["40000000-0000-4000-8000-000000000001"]'::jsonb,
        '["40000000-0000-4000-8000-000000000001", "40000000-0000-4000-8000-000000000002"]'::jsonb,
        'brand_owner', '20000000-0000-4000-8000-000000000001',
        'Round 2 rollback legacy-only evidence',
        statement_timestamp() + interval '1 day', statement_timestamp(), statement_timestamp(),
        'qualified-majority-v2', 2, 'qualified_majority',
        '50000000-0000-4000-8000-000000000002'
      ),
      (
        '30000000-0000-4000-8000-000000000003',
        '10000000-0000-4000-8000-000000000001',
        '20000000-0000-4000-8000-000000000001',
        'remove', 'scheduled',
        (SELECT id FROM public.owner_governance_policies WHERE version = 'qualified-majority-v2'),
        '[]'::jsonb, '[]'::jsonb,
        'brand_owner', '20000000-0000-4000-8000-000000000001',
        'Partially completed scheduled operation',
        statement_timestamp() + interval '1 day', statement_timestamp(), statement_timestamp(),
        'qualified-majority-v2', 0, 'qualified_majority',
        '50000000-0000-4000-8000-000000000003'
      ),
      (
        '30000000-0000-4000-8000-000000000004',
        '10000000-0000-4000-8000-000000000001',
        '20000000-0000-4000-8000-000000000002',
        'remove', 'under_review',
        (SELECT id FROM public.owner_governance_policies WHERE version = 'qualified-majority-v2'),
        '[]'::jsonb, '[]'::jsonb,
        'brand_owner', '20000000-0000-4000-8000-000000000001',
        'Live partially completed governance operation',
        statement_timestamp() + interval '1 day', statement_timestamp(), statement_timestamp(),
        'qualified-majority-v2', 0, 'qualified_majority',
        '50000000-0000-4000-8000-000000000004'
      );
    SQL
  end

  def reject_scheduled_proposal(database)
    database.execute(<<~SQL)
      UPDATE public.owner_assignment_proposals
      SET status = 'rejected',
          lock_version = lock_version + 1,
          updated_at = updated_at + interval '1 second'
      WHERE reason = 'Partially completed scheduled operation';
    SQL
  end

  def governance_policies(database)
    database.query_value(<<~SQL)
      SELECT jsonb_agg(to_jsonb(policy) ORDER BY policy.version)::text
      FROM public.owner_governance_policies AS policy
    SQL
  end
end
