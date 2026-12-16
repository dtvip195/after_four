require "rails_helper"
require Rails.root.join("spec/support/disposable_migration_database")

RSpec.describe "Populated Owner governance history migration" do
  self.use_transactional_tests = false

  OWNER_GOVERNANCE_PRE_MIGRATION_VERSION = "20261214270000"
  OWNER_GOVERNANCE_MIGRATION_VERSION = "20261216120000"

  it "preserves populated governance, invitation, decision, and lifecycle evidence exactly" do
    DisposableMigrationDatabase.open do |database|
      database.migrate!(target: OWNER_GOVERNANCE_PRE_MIGRATION_VERSION)
      fixture = seed_governance_history(database)

      database.migrate_up!(version: OWNER_GOVERNANCE_MIGRATION_VERSION)

      expect(database.query_value("SELECT to_regclass('public.brand_owner_memberships')"))
        .to be_nil
      expect(database.query_value("SELECT to_regclass('public.owner_assignment_history')"))
        .to eq("owner_assignment_history")
      expect(database.query_value("SELECT count(*) FROM owner_assignment_history")).to eq("3")

      departed_history = database.execute(<<~SQL, [ fixture.fetch(:departed_membership_id) ]).first
        SELECT owner_invitation_id, status, effective_from, ended_at, end_reason,
          governance_policy_version, transition_actor_type, transition_actor_id
        FROM owner_assignment_history
        WHERE id = $1
      SQL
      expect(departed_history).to include(
        "owner_invitation_id" => fixture.fetch(:invitation_id),
        "status" => "departed",
        "end_reason" => "Historical voluntary departure",
        "governance_policy_version" => "qualified-majority-v2",
        "transition_actor_type" => "brand_owner",
        "transition_actor_id" => fixture.fetch(:first_owner_id)
      )
      expect(Time.zone.parse(departed_history.fetch("effective_from")).utc)
        .to eq(Time.utc(2026, 8, 1, 9))
      expect(Time.zone.parse(departed_history.fetch("ended_at")).utc)
        .to eq(Time.utc(2026, 10, 15, 9))

      active_proposal = proposal(database, fixture.fetch(:active_proposal_id))
      expect(active_proposal).to include(
        "action" => "suspend",
        "status" => "pending",
        "target_assignment_id" => fixture.fetch(:second_membership_id),
        "legacy_target_assignment_evidence_id" => fixture.fetch(:second_membership_id),
        "eligible_assignment_ids" => [ fixture.fetch(:first_membership_id) ],
        "legacy_eligible_assignment_evidence_ids" => [ fixture.fetch(:first_membership_id) ],
        "policy_version" => "qualified-majority-v2",
        "reason" => "Pending governance review"
      )

      historical_add = proposal(database, fixture.fetch(:add_proposal_id))
      expect(historical_add).to include(
        "action" => "add",
        "status" => "executed",
        "target_assignment_id" => nil,
        "legacy_target_assignment_evidence_id" => nil,
        "eligible_assignment_ids" => [
          fixture.fetch(:first_membership_id), fixture.fetch(:second_membership_id)
        ],
        "legacy_eligible_assignment_evidence_ids" => [
          fixture.fetch(:first_membership_id), fixture.fetch(:second_membership_id)
        ],
        "reason" => "Historical Owner admission"
      )

      historical_removal = proposal(database, fixture.fetch(:remove_proposal_id))
      expect(historical_removal).to include(
        "action" => "remove",
        "status" => "executed",
        "target_assignment_id" => nil,
        "legacy_target_assignment_evidence_id" => fixture.fetch(:departed_membership_id),
        "eligible_assignment_ids" => [ fixture.fetch(:first_membership_id) ],
        "legacy_eligible_assignment_evidence_ids" => [
          fixture.fetch(:first_membership_id), fixture.fetch(:departed_membership_id)
        ],
        "reason" => "Historical removal record"
      )

      decision = database.execute(<<~SQL, [ fixture.fetch(:historical_decision_id) ]).first
        SELECT decider_assignment_id, legacy_decider_assignment_evidence_id,
          decision, reason, decided_at, assurance_level
        FROM owner_assignment_decisions
        WHERE id = $1
      SQL
      expect(decision).to include(
        "decider_assignment_id" => nil,
        "legacy_decider_assignment_evidence_id" => fixture.fetch(:departed_membership_id),
        "decision" => "approve",
        "reason" => "Historical decision evidence",
        "assurance_level" => "legacy_unrecorded"
      )
      expect(Time.zone.parse(decision.fetch("decided_at")).utc)
        .to eq(Time.utc(2026, 10, 13, 9))

      expect(database.query_value(<<~SQL)).to eq(fixture.fetch(:add_proposal_id))
        SELECT owner_assignment_proposal_id
        FROM owner_invitations
        WHERE id = '#{fixture.fetch(:invitation_id)}'
      SQL
      expect do
        database.execute(<<~SQL, [ fixture.fetch(:departed_membership_id) ])
          UPDATE owner_assignment_history SET end_reason = 'rewritten' WHERE id = $1
        SQL
      end.to raise_error(PG::RaiseException, /immutable/i)
    end
  end

  it "blocks an unmappable active proposal, rolls back, and succeeds after the fixture is repaired" do
    DisposableMigrationDatabase.open do |database|
      database.migrate!(target: OWNER_GOVERNANCE_PRE_MIGRATION_VERSION)
      fixture = seed_governance_history(database, omit_second_current_assignment: true)

      failure = database.migrate_up!(version: OWNER_GOVERNANCE_MIGRATION_VERSION, allow_failure: true)

      expect(failure).not_to be_success
      expect("#{failure.stdout}\n#{failure.stderr}")
        .to include("active proposal cannot be mapped to Owner Brand Assignments")
      expect(database.migration_versions).not_to include(OWNER_GOVERNANCE_MIGRATION_VERSION)
      expect(database.query_value("SELECT to_regclass('public.brand_owner_memberships')"))
        .to eq("brand_owner_memberships")
      expect(database.query_value("SELECT to_regclass('public.owner_assignment_history')"))
        .to be_nil

      insert_current_assignment(
        database,
        assignment_id: fixture.fetch(:second_membership_id),
        owner_id: fixture.fetch(:second_owner_id),
        brand_id: fixture.fetch(:brand_id)
      )
      database.migrate_up!(version: OWNER_GOVERNANCE_MIGRATION_VERSION)

      expect(database.migration_versions).to include(OWNER_GOVERNANCE_MIGRATION_VERSION)
      expect(proposal(database, fixture.fetch(:active_proposal_id)))
        .to include(
          "target_assignment_id" => fixture.fetch(:second_membership_id),
          "legacy_target_assignment_evidence_id" => fixture.fetch(:second_membership_id)
        )
    end
  end

  private

  def seed_governance_history(database, omit_second_current_assignment: false)
    ids = Hash.new { |hash, key| hash[key] = SecureRandom.uuid }
    database.execute(<<~SQL, [ ids[:brand_id], "history-#{SecureRandom.hex(6)}" ])
      INSERT INTO brands (id, name, slug, created_at, updated_at)
      VALUES ($1, 'Historical Governance Brand', $2, CURRENT_TIMESTAMP, CURRENT_TIMESTAMP)
    SQL

    %i[first second departed].each_with_index do |owner, index|
      database.execute(<<~SQL, [ ids["#{owner}_owner_id".to_sym], owner.to_s, index + 1 ])
        INSERT INTO owner_identities (
          id, email, display_name, status, activated_at, owner_code, created_at, updated_at
        ) VALUES (
          $1, $2 || '@history.example.test', initcap($2) || ' Historical Owner', 'active',
          '2026-07-01 09:00:00+00', 'history-owner-' || $3,
          '2026-07-01 09:00:00+00', '2026-07-01 09:00:00+00'
        )
      SQL
    end

    insert_membership(
      database,
      id: ids[:first_membership_id],
      brand_id: ids[:brand_id],
      owner_id: ids[:first_owner_id],
      status: "active"
    )
    insert_membership(
      database,
      id: ids[:second_membership_id],
      brand_id: ids[:brand_id],
      owner_id: ids[:second_owner_id],
      status: "active"
    )

    policy_id = database.query_value(<<~SQL)
      SELECT id FROM owner_governance_policies WHERE version = 'qualified-majority-v2'
    SQL
    insert_proposal(
      database,
      id: ids[:add_proposal_id],
      brand_id: ids[:brand_id],
      target_owner_id: ids[:departed_owner_id],
      target_membership_id: nil,
      action: "add",
      status: "executed",
      policy_id: policy_id,
      eligible_membership_ids: [ ids[:first_membership_id], ids[:second_membership_id] ],
      proposed_by_id: ids[:first_owner_id],
      reason: "Historical Owner admission",
      resolved_at: "2026-08-01 09:00:00+00",
      executed_at: "2026-08-01 09:00:00+00"
    )

    database.execute(<<~SQL, [ ids[:invitation_id], ids[:brand_id], ids[:departed_owner_id], ids[:first_owner_id], ids[:add_proposal_id] ])
      INSERT INTO owner_invitations (
        id, brand_id, owner_identity_id, email, token_digest, status,
        invited_by_type, invited_by_id, membership_proposal_id, expires_at,
        accepted_at, created_at, updated_at
      ) VALUES (
        $1, $2, $3, 'departed@history.example.test', '#{'a' * 64}', 'accepted',
        'brand_owner', $4, $5, '2026-08-08 09:00:00+00',
        '2026-08-01 09:00:00+00', '2026-07-31 09:00:00+00', '2026-08-01 09:00:00+00'
      )
    SQL
    insert_membership(
      database,
      id: ids[:departed_membership_id],
      brand_id: ids[:brand_id],
      owner_id: ids[:departed_owner_id],
      status: "departed",
      invitation_id: ids[:invitation_id],
      ended_at: "2026-10-15 09:00:00+00",
      end_reason: "Historical voluntary departure",
      transition_actor_id: ids[:first_owner_id]
    )

    insert_current_assignment(
      database,
      assignment_id: ids[:first_membership_id],
      owner_id: ids[:first_owner_id],
      brand_id: ids[:brand_id]
    )
    unless omit_second_current_assignment
      insert_current_assignment(
        database,
        assignment_id: ids[:second_membership_id],
        owner_id: ids[:second_owner_id],
        brand_id: ids[:brand_id]
      )
    end

    insert_proposal(
      database,
      id: ids[:active_proposal_id],
      brand_id: ids[:brand_id],
      target_owner_id: ids[:second_owner_id],
      target_membership_id: ids[:second_membership_id],
      action: "suspend",
      status: "pending",
      policy_id: policy_id,
      eligible_membership_ids: [ ids[:first_membership_id] ],
      proposed_by_id: ids[:first_owner_id],
      reason: "Pending governance review"
    )
    insert_proposal(
      database,
      id: ids[:remove_proposal_id],
      brand_id: ids[:brand_id],
      target_owner_id: ids[:departed_owner_id],
      target_membership_id: ids[:departed_membership_id],
      action: "remove",
      status: "executed",
      policy_id: policy_id,
      eligible_membership_ids: [ ids[:first_membership_id], ids[:departed_membership_id] ],
      proposed_by_id: ids[:first_owner_id],
      reason: "Historical removal record",
      resolved_at: "2026-10-15 09:00:00+00",
      executed_at: "2026-10-15 09:00:00+00"
    )
    insert_legacy_decision(database, ids)
    ids
  end

  def insert_membership(database, id:, brand_id:, owner_id:, status:, invitation_id: nil,
    ended_at: nil, end_reason: nil,
    transition_actor_id: "00000000-0000-0000-0000-000000000001")
    params = [
      id, brand_id, owner_id, invitation_id, status, ended_at, end_reason, transition_actor_id
    ]
    database.execute(<<~SQL, params)
      INSERT INTO brand_owner_memberships (
        id, brand_id, owner_identity_id, owner_invitation_id, status, generation,
        effective_from, ended_at, end_reason, governance_policy_version,
        transition_actor_type, transition_actor_id, created_at, updated_at
      ) VALUES (
        $1, $2, $3, $4, $5, 1, '2026-08-01 09:00:00+00', $6::timestamptz, $7::text,
        'qualified-majority-v2', 'brand_owner', $8,
        '2026-08-01 09:00:00+00', COALESCE($6::timestamptz, '2026-08-01 09:00:00+00')
      )
    SQL
  end

  def insert_current_assignment(database, assignment_id:, owner_id:, brand_id:)
    database.execute(<<~SQL, [ assignment_id, owner_id, brand_id ])
      INSERT INTO owner_brand_assignments (
        id, owner_identity_id, brand_id, status, assigned_at,
        assigned_by_type, assigned_by_id, created_at, updated_at
      ) VALUES (
        $1, $2, $3, 'active', '2026-08-01 09:00:00+00',
        'system_migration', '00000000-0000-0000-0000-000000000001',
        '2026-08-01 09:00:00+00', '2026-08-01 09:00:00+00'
      )
    SQL
  end

  def insert_proposal(database, id:, brand_id:, target_owner_id:, target_membership_id:,
    action:, status:, policy_id:, eligible_membership_ids:, proposed_by_id:, reason:,
    resolved_at: nil, executed_at: nil)
    params = [
      id, brand_id, target_owner_id, target_membership_id, action, status, policy_id,
      eligible_membership_ids.to_json, proposed_by_id, reason, resolved_at, executed_at,
      SecureRandom.uuid
    ]
    database.execute(<<~SQL, params)
      INSERT INTO owner_membership_proposals (
        id, brand_id, target_owner_identity_id, target_membership_id, action, status,
        governance_policy_id, eligible_membership_ids, proposed_by_type, proposed_by_id,
        reason, root_countersign_required, expires_at, resolved_at, created_at, updated_at,
        policy_version, approval_threshold, decision_rule, executed_at, correlation_id
      ) VALUES (
        $1, $2, $3, $4, $5, $6, $7, $8::jsonb, 'brand_owner', $9,
        $10, false, '2027-01-01 09:00:00+00', $11::timestamptz,
        '2026-07-31 09:00:00+00', COALESCE($11::timestamptz, '2026-07-31 09:00:00+00'),
        'qualified-majority-v2', jsonb_array_length($8::jsonb), 'qualified_majority',
        $12::timestamptz, $13
      )
    SQL
  end

  def insert_legacy_decision(database, ids)
    database.execute("ALTER TABLE owner_membership_decisions DISABLE TRIGGER owner_membership_decisions_validate")
    params = [
      ids[:historical_decision_id], ids[:remove_proposal_id], ids[:departed_owner_id],
      ids[:departed_membership_id]
    ]
    database.execute(<<~SQL, params)
      INSERT INTO owner_membership_decisions (
        id, proposal_id, decider_type, decider_id, decider_membership_id,
        decision, reason, decided_at, assurance_level, created_at, updated_at
      ) VALUES (
        $1, $2, 'brand_owner', $3, $4, 'approve', 'Historical decision evidence',
        '2026-10-13 09:00:00+00', 'legacy_unrecorded',
        '2026-10-13 09:00:00+00', '2026-10-13 09:00:00+00'
      )
    SQL
  ensure
    database.execute("ALTER TABLE owner_membership_decisions ENABLE TRIGGER owner_membership_decisions_validate")
  end

  def proposal(database, id)
    row = database.execute(<<~SQL, [ id ]).first
      SELECT action, status, target_assignment_id, legacy_target_assignment_evidence_id,
        eligible_assignment_ids, legacy_eligible_assignment_evidence_ids,
        policy_version, reason
      FROM owner_assignment_proposals
      WHERE id = $1
    SQL
    row.transform_values do |value|
      value&.start_with?("[") ? JSON.parse(value) : value
    end
  end
end
