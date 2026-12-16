require "rails_helper"
require Rails.root.join("spec/support/disposable_migration_database")

RSpec.describe "Owner governance guard reconciliation migration" do
  self.use_transactional_tests = false

  PREVIOUS_VERSION = 20261216178000
  FORWARD_VERSION = "20261216179000"

  it "repairs the previously recorded guard without rewriting governance policy evidence" do
    DisposableMigrationDatabase.open do |database|
      database.migrate!(target: PREVIOUS_VERSION)
      policies_before = governance_policies(database)

      install_pre_correction_guard(database)
      install_pre_correction_threshold_constraint(database)
      expect(scheduled_rejection_allowed?(database)).to be(false)
      expect(legacy_threshold_evidence_allowed?(database)).to be(false)

      database.migrate_up!(version: FORWARD_VERSION)

      expect(database.migration_versions).to include(FORWARD_VERSION)
      expect(scheduled_rejection_allowed?(database)).to be(true)
      expect(legacy_threshold_evidence_allowed?(database)).to be(true)
      expect(governance_policies(database)).to eq(policies_before)

      database.migrate!(target: PREVIOUS_VERSION)

      expect(database.migration_versions).not_to include(FORWARD_VERSION)
      expect(scheduled_rejection_allowed?(database)).to be(false)
      expect(legacy_threshold_evidence_allowed?(database)).to be(false)
      expect(governance_policies(database)).to eq(policies_before)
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
    raise "Unable to construct the pre-correction Owner governance guard" if stale_definition == current_definition

    database.execute(stale_definition)
  end

  def scheduled_rejection_allowed?(database)
    database.query_value(<<~SQL) == "t"
      SELECT position(
        '(OLD.status = ''scheduled'' AND NEW.status IN (''executed'', ''approved'', ''rejected'''
        IN pg_get_functiondef(
          'public.platform_protect_owner_governance_proposal()'::regprocedure
        )
      ) > 0
    SQL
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

  def legacy_threshold_evidence_allowed?(database)
    database.query_value(<<~SQL) == "t"
      SELECT position(
        'legacy_eligible_assignment_evidence_ids'
        IN pg_get_constraintdef(
          (
            SELECT oid
            FROM pg_constraint
            WHERE conrelid = 'public.owner_assignment_proposals'::regclass
              AND conname = 'owner_assignment_proposals_threshold_valid'
          )
        )
      ) > 0
    SQL
  end

  def governance_policies(database)
    database.query_value(<<~SQL)
      SELECT jsonb_agg(to_jsonb(policy) ORDER BY policy.version)::text
      FROM public.owner_governance_policies AS policy
    SQL
  end
end
