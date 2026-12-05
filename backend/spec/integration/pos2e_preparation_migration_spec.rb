require "rails_helper"
require_relative "../support/disposable_migration_database"

RSpec.describe "POS 2E Preparation migrations" do
  PRE_POS_2E_VERSION = "20261204127000"
  FOUNDATION_VERSION = "20261205100000"
  SYSTEM_AUDIT_VERSION = "20261205101000"
  QUEUE_READ_INDEX_VERSION = "20261205102000"
  EXECUTION_EVIDENCE_VERSION = "20261205103000"
  RECOVERY_HARDENING_VERSION = "20261205104000"
  DELIVERY_LEASE_VERSION = "20261205105000"
  PREPARATION_TRANSITION_CONTRACT_VERSION = "20261205106000"
  AUTHORITY_BOUNDARY_VERSION = "20261205107000"
  AUTHORITY_COMPLETION_VERSION = "20261205108000"
  PAYMENT_AUTHORITY_VERSION = "20261205109000"
  CANONICAL_PAYMENT_AUDIT_VERSION = "20261205110000"
  PAYMENT_RECONCILIATION_VERSION = "20261205111000"
  CONTROLLED_BANK_SETTLEMENT_VERSION = "20261205112000"
  PAYMENT_REFUND_FOUNDATION_VERSION = "20261205113000"
  PAYMENT_REFUND_AUTHORITY_VERSION = "20261205114000"
  PAYMENT_ACTIVITY_VERSION = "20261205115000"
  REFUND_OWNER_APPROVAL_VERSION = "20261205116000"

  it "preserves populated Dispatch and Outbox evidence without fabricating Ticket history" do
    DisposableMigrationDatabase.open do |database|
      database.migrate!(target: PRE_POS_2E_VERSION)
      references = database.insert_reference_fixture
      evidence = insert_pending_dispatch(database, branch_id: references.fetch(:branch_id))

      database.migrate!(target: FOUNDATION_VERSION)

      expect(database.query_value(
        "SELECT status FROM preparation_dispatches WHERE id = '#{evidence.fetch(:dispatch_id)}'"
      )).to eq("pending")
      expect(database.query_value(
        "SELECT status FROM outbox_events WHERE id = '#{evidence.fetch(:outbox_event_id)}'"
      )).to eq("pending")
      expect(database.query_value("SELECT count(*) FROM preparation_tickets")).to eq("0")
      expect(database.query_value("SELECT count(*) FROM preparation_items")).to eq("0")

      database.migrate!(target: SYSTEM_AUDIT_VERSION)

      expect(database.query_value(<<~SQL)).to eq("system")
        SELECT actor_type
          FROM organization_audit_event_catalog
         WHERE producer_key = 'preparation.dispatch_consumer'
           AND event_type = 'preparation.ticket.created'
           AND event_version = 1
      SQL
      expect(database.migration_versions).to include(FOUNDATION_VERSION, SYSTEM_AUDIT_VERSION)
    end
  end

  it "adds the created-at queue index concurrently without rewriting populated evidence" do
    DisposableMigrationDatabase.open do |database|
      database.migrate!(target: SYSTEM_AUDIT_VERSION)
      references = database.insert_reference_fixture
      evidence = insert_pending_dispatch(database, branch_id: references.fetch(:branch_id))

      database.migrate!(target: QUEUE_READ_INDEX_VERSION)

      expect(database.query_value(
        "SELECT status FROM preparation_dispatches WHERE id = '#{evidence.fetch(:dispatch_id)}'"
      )).to eq("pending")
      expect(database.query_value(<<~SQL)).to eq("2")
        SELECT count(*)
          FROM pg_indexes
         WHERE schemaname = 'public'
           AND indexname IN (
             'index_preparation_tickets_on_branch_created_id',
             'index_preparation_tickets_on_branch_status_created_id'
           )
      SQL
    end
  end

  it "adds empty execution evidence and approved human events without fabricating history" do
    DisposableMigrationDatabase.open do |database|
      database.migrate!(target: QUEUE_READ_INDEX_VERSION)
      references = database.insert_reference_fixture
      evidence = insert_pending_dispatch(database, branch_id: references.fetch(:branch_id))

      database.migrate!(target: EXECUTION_EVIDENCE_VERSION)

      expect(database.query_value(
        "SELECT status FROM preparation_dispatches WHERE id = '#{evidence.fetch(:dispatch_id)}'"
      )).to eq("pending")
      expect(database.query_value("SELECT count(*) FROM preparation_tickets")).to eq("0")
      expect(database.query_value("SELECT count(*) FROM preparation_execution_receipts")).to eq("0")
      expect(database.query_value(<<~SQL)).to eq("3")
        SELECT count(*)
          FROM organization_audit_event_catalog
         WHERE producer_key = 'preparation.pos_operations'
           AND event_type IN (
             'preparation.item.started',
             'preparation.item.completed',
             'preparation.ticket.completed'
           )
           AND actor_type = 'human'
           AND event_version = 1
      SQL
      expect(database.migration_versions).to include(EXECUTION_EVIDENCE_VERSION)
    end
  end

  it "preserves compatible pending Dispatch attempts while adding recovery provenance controls" do
    DisposableMigrationDatabase.open do |database|
      database.migrate!(target: EXECUTION_EVIDENCE_VERSION)
      references = database.insert_reference_fixture
      evidence = insert_pending_dispatch(database, branch_id: references.fetch(:branch_id))
      attempt_id = SecureRandom.uuid
      actor_id = SecureRandom.uuid
      database.with_sql_connection do |connection|
        connection.exec_params(<<~SQL, [ attempt_id, evidence.fetch(:dispatch_id), actor_id ])
          INSERT INTO preparation_dispatch_attempts (
            id, preparation_dispatch_id, attempt_number, status, idempotency_key,
            actor_id, started_at, created_at, updated_at
          ) VALUES ($1, $2, 1, 'started', 'compatible-legacy-recovery-attempt', $3, now(), now(), now())
        SQL
      end

      database.migrate!(target: RECOVERY_HARDENING_VERSION)

      expect(database.query_value(<<~SQL)).to eq("human:started")
        SELECT actor_type || ':' || status
          FROM preparation_dispatch_attempts
         WHERE id = '#{attempt_id}'::uuid
      SQL
      expect(database.query_value("SELECT count(*) FROM preparation_tickets")).to eq("0")
      expect(database.query_value("SELECT count(*) FROM preparation_items")).to eq("0")
      expect(database.migration_versions).to include(RECOVERY_HARDENING_VERSION)
    end
  end

  it "applies the lease and transition contracts to an empty database" do
    DisposableMigrationDatabase.open do |database|
      database.migrate!(target: PREPARATION_TRANSITION_CONTRACT_VERSION)

      expect(database.migration_versions).to include(
        DELIVERY_LEASE_VERSION,
        PREPARATION_TRANSITION_CONTRACT_VERSION
      )
      expect(database.query_value("SELECT count(*) FROM preparation_dispatch_quarantines")).to eq("0")
      expect(database.query_value("SELECT count(*) FROM preparation_transition_contexts")).to eq("0")
      expect(database.query_value(<<~SQL)).to eq("2")
        SELECT count(*) FROM pg_proc
         WHERE oid IN (
           'public.preparation_claim_dispatch_delivery(uuid,uuid,uuid,character varying,timestamp with time zone,integer,timestamp with time zone)'::regprocedure,
           'public.preparation_open_intake_transition(uuid,uuid,uuid,uuid)'::regprocedure
         )
      SQL
    end
  end

  it "rejects unclassified failed historical attempts atomically in migration 1040" do
    DisposableMigrationDatabase.open do |database|
      database.migrate!(target: EXECUTION_EVIDENCE_VERSION)
      references = database.insert_reference_fixture
      evidence = insert_pending_dispatch(database, branch_id: references.fetch(:branch_id))
      database.with_sql_connection do |connection|
        connection.exec_params(<<~SQL, [ SecureRandom.uuid, evidence.fetch(:dispatch_id), SecureRandom.uuid ])
          INSERT INTO preparation_dispatch_attempts (
            id, preparation_dispatch_id, attempt_number, status, idempotency_key,
            actor_id, started_at, completed_at, error_code, created_at, updated_at
          ) VALUES ($1, $2, 1, 'failed', 'unclassified-legacy-failure', $3,
                    now() - interval '1 minute', now(), 'legacy_failure', now(), now())
        SQL
      end

      result = database.migrate!(target: RECOVERY_HARDENING_VERSION, allow_failure: true)

      expect(result).not_to be_success
      expect(result.stderr + result.stdout).to include("unsupported historical attempt")
      expect(database.migration_versions).not_to include(RECOVERY_HARDENING_VERSION)
      expect(database.query_value(<<~SQL)).to eq("0")
        SELECT count(*) FROM information_schema.columns
         WHERE table_schema = 'public' AND table_name = 'preparation_dispatch_attempts'
           AND column_name = 'failure_classification'
      SQL
    end
  end

  it "rejects pre-lease system attempts instead of inventing lease evidence" do
    DisposableMigrationDatabase.open do |database|
      database.migrate!(target: RECOVERY_HARDENING_VERSION)
      references = database.insert_reference_fixture
      evidence = insert_pending_dispatch(database, branch_id: references.fetch(:branch_id))
      database.with_sql_connection do |connection|
        connection.exec_params(
          <<~SQL,
            INSERT INTO preparation_dispatch_attempts (
              id, preparation_dispatch_id, attempt_number, status, idempotency_key,
              actor_type, actor_id, outbox_event_id, system_invocation_id,
              started_at, created_at, updated_at
            ) VALUES ($1, $2, 1, 'started', 'pre-lease-system-attempt',
                      'system', NULL, $3, $3, now(), now(), now())
          SQL
          [ SecureRandom.uuid, evidence.fetch(:dispatch_id), evidence.fetch(:outbox_event_id) ]
        )
      end

      result = database.migrate!(target: DELIVERY_LEASE_VERSION, allow_failure: true)

      expect(result).not_to be_success
      expect(result.stderr + result.stdout).to include("started historical system attempt")
      expect(database.migration_versions).not_to include(DELIVERY_LEASE_VERSION)
      expect(database.query_value("SELECT to_regclass('public.preparation_dispatch_quarantines')")).to be_nil
    end
  end

  it "preserves terminal pre-lease system evidence without inventing a historical lease" do
    DisposableMigrationDatabase.open do |database|
      database.migrate!(target: RECOVERY_HARDENING_VERSION)
      references = database.insert_reference_fixture
      evidence = insert_pending_dispatch(database, branch_id: references.fetch(:branch_id))
      attempt_id = SecureRandom.uuid
      database.with_sql_connection do |connection|
        connection.exec_params(
          <<~SQL,
            INSERT INTO preparation_dispatch_attempts (
              id, preparation_dispatch_id, attempt_number, status, idempotency_key,
              actor_type, actor_id, outbox_event_id, system_invocation_id,
              started_at, completed_at, created_at, updated_at
            ) VALUES ($1, $2, 1, 'succeeded', 'terminal-pre-lease-system-attempt',
                      'system', NULL, $3, $3, now() - interval '1 minute', now(), now(), now())
          SQL
          [ attempt_id, evidence.fetch(:dispatch_id), evidence.fetch(:outbox_event_id) ]
        )
      end

      database.migrate!(target: PREPARATION_TRANSITION_CONTRACT_VERSION)

      expect(database.query_value(<<~SQL)).to eq("succeeded:unleased")
        SELECT status || ':' || CASE WHEN lease_token IS NULL THEN 'unleased' ELSE 'leased' END
          FROM preparation_dispatch_attempts WHERE id = '#{attempt_id}'::uuid
      SQL
    end
  end

  it "preserves compatible settled handoffs and replaces caller-controlled worker functions" do
    DisposableMigrationDatabase.open do |database|
      database.migrate!(target: PREPARATION_TRANSITION_CONTRACT_VERSION)
      references = database.insert_reference_fixture
      evidence = insert_pending_dispatch(
        database,
        branch_id: references.fetch(:branch_id),
        settled: true
      )

      database.migrate!(target: AUTHORITY_BOUNDARY_VERSION)

      expect(database.migration_versions).to include(AUTHORITY_BOUNDARY_VERSION)
      expect(database.query_value(
        "SELECT count(*) FROM preparation_dispatches WHERE id = '#{evidence.fetch(:dispatch_id)}'"
      )).to eq("1")
      expect(database.query_value("SELECT count(*) FROM preparation_settlement_contexts")).to eq("0")
      expect(database.query_value(<<~SQL)).to eq("new:old-removed")
        SELECT
          CASE WHEN to_regprocedure(
            'public.preparation_claim_dispatch_delivery(uuid,uuid,uuid,character varying)'
          ) IS NOT NULL THEN 'new' ELSE 'new-missing' END || ':' ||
          CASE WHEN to_regprocedure(
            'public.preparation_claim_dispatch_delivery(uuid,uuid,uuid,character varying,timestamp with time zone,integer,timestamp with time zone)'
          ) IS NULL THEN 'old-removed' ELSE 'old-present' END
      SQL
    end
  end

  it "rejects incompatible unsettled historical handoffs atomically in migration 1070" do
    DisposableMigrationDatabase.open do |database|
      database.migrate!(target: PREPARATION_TRANSITION_CONTRACT_VERSION)
      references = database.insert_reference_fixture
      evidence = insert_pending_dispatch(database, branch_id: references.fetch(:branch_id))

      result = database.migrate!(target: AUTHORITY_BOUNDARY_VERSION, allow_failure: true)

      expect(result).not_to be_success
      expect(result.stderr + result.stdout).to include("incompatible historical handoff")
      expect(database.migration_versions).not_to include(AUTHORITY_BOUNDARY_VERSION)
      expect(database.query_value("SELECT to_regclass('public.preparation_settlement_contexts')")).to be_nil
      expect(database.query_value(
        "SELECT count(*) FROM preparation_dispatches WHERE id = '#{evidence.fetch(:dispatch_id)}'"
      )).to eq("1")
      expect(database.query_value(<<~SQL)).to eq("old-retained")
        SELECT CASE WHEN to_regprocedure(
          'public.preparation_claim_dispatch_delivery(uuid,uuid,uuid,character varying,timestamp with time zone,integer,timestamp with time zone)'
        ) IS NOT NULL THEN 'old-retained' ELSE 'old-missing' END
      SQL
    end
  end

  it "preserves compatible populated handoffs through the authority completion migrations" do
    DisposableMigrationDatabase.open do |database|
      database.migrate!(target: PREPARATION_TRANSITION_CONTRACT_VERSION)
      references = database.insert_reference_fixture
      evidence = insert_pending_dispatch(
        database,
        branch_id: references.fetch(:branch_id),
        settled: true
      )

      database.migrate!(target: PAYMENT_AUTHORITY_VERSION)

      expect(database.migration_versions).to include(
        AUTHORITY_BOUNDARY_VERSION,
        AUTHORITY_COMPLETION_VERSION,
        PAYMENT_AUTHORITY_VERSION
      )
      expect(database.query_value(
        "SELECT count(*) FROM preparation_dispatches WHERE id = '#{evidence.fetch(:dispatch_id)}'"
      )).to eq("1")
      expect(database.query_value("SELECT count(*) FROM preparation_dispatch_failure_evidence")).to eq("0")
      expect(database.query_value("SELECT count(*) FROM payment_settlement_transition_contexts")).to eq("0")
      expect(database.query_value(<<~SQL)).to eq("2")
        SELECT count(*) FROM pg_proc
         WHERE oid IN (
           'public.preparation_list_dispatch_candidates(timestamp with time zone,integer)'::regprocedure,
           'public.payment_open_settlement_transition(character varying,uuid,uuid,bigint,character varying,character varying,uuid,uuid,uuid,uuid,uuid,character varying,character varying,uuid,uuid,uuid,uuid,timestamp with time zone)'::regprocedure
         )
      SQL
    end
  end

  it "adds canonical Payment registrations without fabricating financial history" do
    DisposableMigrationDatabase.open do |database|
      database.migrate!(target: PAYMENT_AUTHORITY_VERSION)

      database.migrate!(target: CANONICAL_PAYMENT_AUDIT_VERSION)

      expect(database.query_value(<<~SQL)).to eq("3")
        SELECT count(*) FROM organization_audit_event_catalog
         WHERE producer_key = 'payments.pos_operations'
           AND event_type IN (
             'payments.settlement.confirmed',
             'payments.settlement.amount_mismatch',
             'payments.settlement.late_success_recorded'
           )
           AND actor_type = 'human'
           AND event_version = 1
      SQL
      expect(database.query_value("SELECT count(*) FROM organization_audit_events")).to eq("0")
      expect(database.query_value(<<~SQL)).to eq("new-only")
        SELECT CASE
          WHEN to_regprocedure(
            'public.payment_complete_settlement_transition(uuid,uuid,uuid)'
          ) IS NOT NULL
          AND to_regprocedure(
            'public.payment_complete_settlement_transition(uuid,uuid)'
          ) IS NULL
          THEN 'new-only' ELSE 'incompatible' END
      SQL
      expect(database.query_value(<<~SQL)).to eq("YES")
        SELECT is_nullable
          FROM information_schema.columns
         WHERE table_schema = 'public'
           AND table_name = 'payment_settlement_transition_contexts'
           AND column_name = 'organization_audit_event_id'
      SQL
      expect(database.migration_versions).to include(CANONICAL_PAYMENT_AUDIT_VERSION)
    end
  end

  it "adds empty reconciliation evidence and controlled bank authority without fabricating history" do
    DisposableMigrationDatabase.open do |database|
      database.migrate!(target: CANONICAL_PAYMENT_AUDIT_VERSION)

      database.migrate!(target: CONTROLLED_BANK_SETTLEMENT_VERSION)

      expect(database.query_value("SELECT count(*) FROM payment_reconciliation_evidence")).to eq("0")
      expect(database.query_value("SELECT count(*) FROM payment_reconciliation_cases")).to eq("0")
      expect(database.query_value("SELECT count(*) FROM payment_reconciliation_decisions")).to eq("0")
      expect(database.query_value(<<~SQL)).to eq("5")
        SELECT count(*) FROM organization_audit_event_catalog
         WHERE registration_id IN (
           'c4000000-0000-4000-8000-000000000304'::uuid,
           'c4000000-0000-4000-8000-000000000305'::uuid,
           'c4000000-0000-4000-8000-000000000306'::uuid,
           'c4000000-0000-4000-8000-000000000307'::uuid,
           'c4000000-0000-4000-8000-000000000308'::uuid
         )
      SQL
      expect(database.query_value(<<~SQL)).to eq("new-only")
        SELECT CASE WHEN to_regprocedure(
          'public.payment_open_settlement_transition(character varying,uuid,uuid,bigint,character varying,character varying,uuid,uuid,uuid,uuid,uuid,character varying,character varying,uuid,uuid,uuid,uuid,timestamp with time zone,character varying,uuid)'
        ) IS NOT NULL AND to_regprocedure(
          'public.payment_open_settlement_transition(character varying,uuid,uuid,bigint,character varying,character varying,uuid,uuid,uuid,uuid,uuid,character varying,character varying,uuid,uuid,uuid,uuid,timestamp with time zone)'
        ) IS NULL THEN 'new-only' ELSE 'incompatible' END
      SQL
      expect(database.query_value("SELECT count(*) FROM organization_audit_events")).to eq("0")
      expect(database.migration_versions).to include(
        PAYMENT_RECONCILIATION_VERSION,
        CONTROLLED_BANK_SETTLEMENT_VERSION
      )
    end
  end

  it "adds empty protected refund operations without fabricating financial history" do
    DisposableMigrationDatabase.open do |database|
      database.migrate!(target: CONTROLLED_BANK_SETTLEMENT_VERSION)

      database.migrate!(target: PAYMENT_REFUND_AUTHORITY_VERSION)

      expect(database.query_value("SELECT count(*) FROM payment_refunds")).to eq("0")
      expect(database.query_value("SELECT count(*) FROM payment_refund_approvals")).to eq("0")
      expect(database.query_value("SELECT count(*) FROM payment_refund_execution_attempts"))
        .to eq("0")
      expect(database.query_value(<<~SQL)).to eq("5")
        SELECT count(*) FROM organization_audit_event_catalog
         WHERE registration_id BETWEEN
           'c4000000-0000-4000-8000-000000000309'::uuid AND
           'c4000000-0000-4000-8000-000000000313'::uuid
      SQL
      expect(database.query_value(<<~SQL)).to eq("protected")
        SELECT CASE WHEN
          to_regprocedure(
            'public.payment_request_refund(character varying,uuid,uuid,uuid,uuid,uuid,character varying,character varying,uuid,uuid,uuid,timestamp with time zone,uuid,uuid,uuid,bigint,character varying,character varying,character varying,timestamp with time zone)'
          ) IS NOT NULL AND
          to_regprocedure(
            'public.payment_record_refund_execution(character varying,uuid,uuid,uuid,uuid,uuid,character varying,character varying,uuid,uuid,uuid,timestamp with time zone,uuid,uuid,uuid,character varying,character varying,character varying,character varying,character varying,timestamp with time zone)'
          ) IS NOT NULL
          THEN 'protected' ELSE 'missing' END
      SQL
      expect(database.query_value("SELECT count(*) FROM organization_audit_events")).to eq("0")
      expect(database.migration_versions).to include(
        PAYMENT_REFUND_FOUNDATION_VERSION,
        PAYMENT_REFUND_AUTHORITY_VERSION
      )
    end
  end

  it "refuses incompatible populated refund state without partially applying migration 1130" do
    DisposableMigrationDatabase.open do |database|
      database.migrate!(target: PREPARATION_TRANSITION_CONTRACT_VERSION)
      references = database.insert_reference_fixture
      insert_pending_dispatch(database, branch_id: references.fetch(:branch_id), settled: true)
      database.migrate!(target: CONTROLLED_BANK_SETTLEMENT_VERSION)
      database.execute(<<~SQL)
        UPDATE payments
           SET funding_status = 'fully_refunded', refunded_amount = 0
      SQL

      result = database.migrate!(target: PAYMENT_REFUND_FOUNDATION_VERSION, allow_failure: true)

      expect(result).not_to be_success
      expect(result.stderr + result.stdout).to match(/payments_refund_state_consistent/i)
      expect(database.migration_versions).not_to include(PAYMENT_REFUND_FOUNDATION_VERSION)
      expect(database.query_value("SELECT to_regclass('public.payment_refunds')")).to be_nil
      expect(database.query_value(<<~SQL)).to eq("0")
        SELECT count(*) FROM organization_audit_event_catalog
         WHERE registration_id BETWEEN
           'c4000000-0000-4000-8000-000000000309'::uuid AND
           'c4000000-0000-4000-8000-000000000313'::uuid
      SQL
    end
  end

  it "adds protected financial activity reads without fabricating Payment evidence" do
    DisposableMigrationDatabase.open do |database|
      database.migrate!(target: PAYMENT_REFUND_AUTHORITY_VERSION)

      database.migrate!(target: PAYMENT_ACTIVITY_VERSION)

      expect(database.query_value(<<~SQL)).to eq("protected")
        SELECT CASE WHEN to_regprocedure(
          'public.payment_list_activity(character varying,uuid,uuid,uuid,uuid,uuid,character varying,character varying,uuid,uuid,uuid,timestamp with time zone,uuid,timestamp with time zone,character varying,uuid,integer)'
        ) IS NOT NULL THEN 'protected' ELSE 'missing' END
      SQL
      expect(database.query_value("SELECT count(*) FROM payment_attempts")).to eq("0")
      expect(database.query_value("SELECT count(*) FROM payment_reconciliation_evidence")).to eq("0")
      expect(database.query_value("SELECT count(*) FROM payment_refunds")).to eq("0")
      expect(database.migration_versions).to include(PAYMENT_ACTIVITY_VERSION)
    end
  end

  it "enforces Owner-only Refund approval without fabricating approval history" do
    DisposableMigrationDatabase.open do |database|
      database.migrate!(target: PAYMENT_ACTIVITY_VERSION)

      database.migrate!(target: REFUND_OWNER_APPROVAL_VERSION)

      expect(database.query_value(<<~SQL)).to include("authority_kind", "'owner'")
        SELECT pg_get_constraintdef(oid)
          FROM pg_constraint
         WHERE conname = 'payment_refund_approvals_owner_authority'
      SQL
      expect(database.query_value("SELECT count(*) FROM payment_refund_approvals")).to eq("0")
      expect(database.migration_versions).to include(REFUND_OWNER_APPROVAL_VERSION)
    end
  end

  it "rejects unsupported unquarantined failure history atomically in migration 1080" do
    DisposableMigrationDatabase.open do |database|
      database.migrate!(target: PREPARATION_TRANSITION_CONTRACT_VERSION)
      references = database.insert_reference_fixture
      evidence = insert_pending_dispatch(
        database,
        branch_id: references.fetch(:branch_id),
        settled: true
      )
      database.migrate!(target: AUTHORITY_BOUNDARY_VERSION)
      database.execute(
        <<~SQL,
          INSERT INTO preparation_dispatch_attempts (
            id, preparation_dispatch_id, attempt_number, status, idempotency_key,
            actor_type, outbox_event_id, system_invocation_id, started_at, completed_at,
            failure_classification, error_code, failure_reference, lease_token, lease_owner,
            lease_expires_at, heartbeat_at, created_at, updated_at
          ) VALUES (
            $1::uuid, $2::uuid, 1, 'failed', 'unsupported-authority-history',
            'system', $3::uuid, $3::uuid, now() - interval '1 minute', now(),
            'transient', 'order_snapshot_unavailable', $4::uuid, $5::uuid,
            'preparation.dispatch_consumer', now() + interval '1 minute', now(), now(), now()
          )
        SQL
        [
          SecureRandom.uuid,
          evidence.fetch(:dispatch_id),
          evidence.fetch(:outbox_event_id),
          SecureRandom.uuid,
          SecureRandom.uuid
        ]
      )

      result = database.migrate!(target: AUTHORITY_COMPLETION_VERSION, allow_failure: true)

      expect(result).not_to be_success
      expect(result.stderr + result.stdout).to include(
        "unquarantined Preparation failure history requires evidence reconciliation"
      )
      expect(database.migration_versions).not_to include(AUTHORITY_COMPLETION_VERSION)
      expect(database.query_value(
        "SELECT to_regclass('public.preparation_dispatch_failure_evidence')"
      )).to be_nil
    end
  end

  it "times out safely without partially applying migration 1040" do
    DisposableMigrationDatabase.open do |database|
      database.migrate!(target: EXECUTION_EVIDENCE_VERSION)

      database.with_sql_connection do |blocker|
        blocker.exec("BEGIN")
        blocker.exec("LOCK TABLE public.preparation_dispatch_attempts IN ACCESS EXCLUSIVE MODE")
        result = database.migrate!(target: RECOVERY_HARDENING_VERSION, allow_failure: true)

        expect(result).not_to be_success
        expect(result.stderr + result.stdout).to match(/lock timeout|canceling statement due to lock timeout/i)
        expect(database.migration_versions).not_to include(RECOVERY_HARDENING_VERSION)
        expect(database.query_value(<<~SQL)).to eq("0")
          SELECT count(*) FROM information_schema.columns
           WHERE table_schema = 'public' AND table_name = 'preparation_dispatch_attempts'
             AND column_name = 'actor_type'
        SQL
      ensure
        blocker.exec("ROLLBACK") if blocker.transaction_status != PG::PQTRANS_IDLE
      end
    end
  end

  it "locks the Preparation failure-history preflight before applying migration 1080" do
    DisposableMigrationDatabase.open do |database|
      database.migrate!(target: AUTHORITY_BOUNDARY_VERSION)

      database.with_sql_connection do |blocker|
        blocker.exec("BEGIN")
        blocker.exec(
          "LOCK TABLE public.preparation_dispatch_attempts IN ROW EXCLUSIVE MODE"
        )
        result = database.migrate!(target: AUTHORITY_COMPLETION_VERSION, allow_failure: true)

        expect(result).not_to be_success
        expect(result.stderr + result.stdout).to match(
          /lock timeout|canceling statement due to lock timeout/i
        )
        expect(database.migration_versions).not_to include(AUTHORITY_COMPLETION_VERSION)
        expect(database.query_value(
          "SELECT to_regclass('public.preparation_dispatch_failure_evidence')"
        )).to be_nil
      ensure
        blocker.exec("ROLLBACK") if blocker.transaction_status != PG::PQTRANS_IDLE
      end
    end
  end

  private

  def insert_pending_dispatch(database, branch_id:, settled: false)
    order_id = SecureRandom.uuid
    payment_id = SecureRandom.uuid
    dispatch_id = SecureRandom.uuid
    outbox_event_id = SecureRandom.uuid
    actor_id = SecureRandom.uuid
    requested_at = Time.utc(2026, 12, 5, 10, 0, 0)
    database.with_sql_connection do |connection|
      connection.exec("BEGIN")
      connection.exec_params(<<~SQL, [ order_id, branch_id, actor_id, requested_at ])
        INSERT INTO orders (
          id, branch_id, created_by_actor_id, order_number, channel, status,
          total_amount, currency_code, creation_idempotency_key,
          confirmation_idempotency_key, confirmed_at, payment_expires_at,
          creation_request_fingerprint, confirmation_request_fingerprint,
          commercial_schema_version, lock_version, created_at, updated_at
        ) VALUES (
          $1, $2, $3, 'AF-POS2E-MIGRATION', 'takeaway', 'confirmed',
          80000, 'VND', 'pos2e-migration-create', 'pos2e-migration-confirm',
          $4::timestamptz, $4::timestamptz + interval '5 minutes', '#{"a" * 64}', '#{"b" * 64}',
          1, 0, $4, $4
        )
      SQL
      connection.exec_params(<<~SQL, [ payment_id, order_id, requested_at ])
        INSERT INTO payments (
          id, order_id, target_amount, currency_code, created_at, updated_at
        ) VALUES ($1, $2, 80000, 'VND', $3, $3)
      SQL
      if settled
        connection.exec_params(<<~SQL, [ SecureRandom.uuid, payment_id, actor_id, requested_at ])
          INSERT INTO payment_attempts (
            id, payment_id, method, status, requested_amount, confirmed_amount,
            currency_code, idempotency_key, confirmed_by_actor_id, confirmed_at,
            created_at, updated_at
          ) VALUES (
            $1, $2, 'cash', 'succeeded', 80000, 80000, 'VND',
            'pos2e-migration-settlement', $3, $4, $4, $4
          )
        SQL
        connection.exec_params(<<~SQL, [ payment_id, requested_at ])
          UPDATE payments
             SET funding_status = 'fully_paid', attempt_activity = 'idle',
                 successful_amount = target_amount, fully_settled_at = $2,
                 updated_at = $2
           WHERE id = $1
        SQL
      end
      connection.exec_params(<<~SQL, [ dispatch_id, order_id, payment_id, branch_id, requested_at ])
        INSERT INTO preparation_dispatches (
          id, order_id, payment_id, branch_id, status, idempotency_key,
          requested_at, lock_version, created_at, updated_at
        ) VALUES ($1, $2, $3, $4, 'pending', 'pos2e-migration-dispatch', $5, 0, $5, $5)
      SQL
      connection.exec_params(<<~SQL, [ outbox_event_id, dispatch_id, order_id, payment_id, branch_id, requested_at ])
        INSERT INTO outbox_events (
          id, event_key, event_type, aggregate_type, aggregate_id, payload,
          status, delivery_attempts, occurred_at, available_at, created_at, updated_at
        ) VALUES (
          $1, 'preparation.dispatch_requested:' || $2::text,
          'preparation.dispatch_requested', 'PreparationDispatch', $2::uuid,
          jsonb_build_object('order_id', $3::text, 'payment_id', $4::text, 'branch_id', $5::text),
          'pending', 0, $6, $6, $6, $6
        )
      SQL
      connection.exec("COMMIT")
    rescue StandardError
      connection.exec("ROLLBACK")
      raise
    end
    { dispatch_id:, outbox_event_id: }
  end
end
