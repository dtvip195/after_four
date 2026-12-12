require "rails_helper"
require "digest"
require "json"
require "time"
require "timeout"
require_relative "../support/disposable_migration_database"

RSpec.describe "Catalog Price actor migration" do
  self.use_transactional_tests = false

  PRE_ACTOR_MIGRATION_VERSION = "20261204104000"
  FINAL_POS_2C_MIGRATION_VERSION = "20261204106000"
  PRICE_REGISTRATION_ID = "b4000000-0000-4000-8000-000000000107"

  it "repairs a database that recorded 1040 before the request-bound replay contract existed" do
    DisposableMigrationDatabase.open do |database|
      database.migrate!(target: "20261204103000")
      database.execute(<<~SQL)
        INSERT INTO public.schema_migrations (version) VALUES ('20261204104000')
      SQL
      fixture = install_retained_price(database, append_audit: false)

      database.migrate!(target: "20261204105000")

      expect(database.query_value(<<~SQL)).to eq("1")
        SELECT count(*)
        FROM information_schema.columns
        WHERE table_schema = 'public'
          AND table_name = 'catalog_runtime_mutation_contexts'
          AND column_name = 'replay_key'
      SQL
      expect(database.query_value(<<~SQL)).to eq("true")
        SELECT (
          to_regprocedure(
            'public.catalog_open_runtime_mutation(varchar,varchar,uuid,uuid,uuid,uuid,uuid,uuid,uuid,uuid,uuid,varchar)'
          ) IS NOT NULL
        )::text
      SQL
      expect(database.query_value(<<~SQL)).to eq("true")
        SELECT (
          position(
            'SET failed_attempts = CASE' IN pg_get_functiondef(
              'public.identity_authenticate_credentials(uuid,varchar,varchar)'::regprocedure
            )
          ) > 0
        )::text
      SQL
      expect(database.query_value(<<~SQL)).to be_nil
        SELECT created_by_actor_id::text
        FROM public.catalog_price_versions
        WHERE id = '#{fixture.fetch(:price_id)}'::uuid
      SQL
    end
  end

  it "reconciles exact historical evidence while retaining unverified creators without attribution" do
    DisposableMigrationDatabase.open do |database|
      database.migrate!(target: PRE_ACTOR_MIGRATION_VERSION)
      verified = install_retained_price(database, append_audit: false, create_price: false)
      authorization = install_runtime_authorizations(database, retained: verified)
      runtime_role = install_pre_1060_runtime_role(database)
      grant_legacy_catalog_runtime(database, runtime_role:)
      create_price_through_pre_1050_supported_runtime(
        database,
        fixture: verified,
        authorization:,
        runtime_role:
      )
      unverified = install_retained_price(database, append_audit: false)
      prices_before = database.query_rows(<<~SQL)
        SELECT id::text, amount_minor::text, lifecycle_status, effective_from::text,
               effective_until::text, submitted_at::text, published_at::text,
               cancelled_at::text, publication_decision_reference::text,
               created_at::text, updated_at::text, creation_request_fingerprint,
               creation_result::text
        FROM public.catalog_price_versions
        ORDER BY id
      SQL

      database.migrate!(target: "20261204105000")

      expect(database.query_rows(<<~SQL)).to eq(prices_before)
        SELECT id::text, amount_minor::text, lifecycle_status, effective_from::text,
               effective_until::text, submitted_at::text, published_at::text,
               cancelled_at::text, publication_decision_reference::text,
               created_at::text, updated_at::text, creation_request_fingerprint,
               creation_result::text
        FROM public.catalog_price_versions
        ORDER BY id
      SQL
      expect(database.query_value(<<~SQL)).to eq(verified.fetch(:actor_id))
        SELECT created_by_actor_id::text
        FROM public.catalog_price_versions
        WHERE id = '#{verified.fetch(:price_id)}'::uuid
      SQL
      expect(database.query_value(<<~SQL)).to be_nil
        SELECT created_by_actor_id::text
        FROM public.catalog_price_versions
        WHERE id = '#{unverified.fetch(:price_id)}'::uuid
      SQL
      expect(database.query_value(<<~SQL)).to eq("YES")
        SELECT is_nullable
        FROM information_schema.columns
        WHERE table_schema = 'public'
          AND table_name = 'catalog_price_versions'
          AND column_name = 'created_by_actor_id'
      SQL
    end
  end

  it "verifies a complete post-041010 envelope with durable actor provenance" do
    DisposableMigrationDatabase.open do |database|
      database.migrate!(target: PRE_ACTOR_MIGRATION_VERSION)
      fixture = install_retained_price(database, append_audit: false, create_price: false)
      authorization = install_runtime_authorizations(database, retained: fixture)
      runtime_role = install_pre_1060_runtime_role(database)
      grant_legacy_catalog_runtime(database, runtime_role:)
      create_price_through_pre_1050_supported_runtime(
        database,
        fixture:,
        authorization:,
        runtime_role:
      )
      event_before = creation_event_metadata(database, fixture)
      post_041010_after = JSON.parse(event_before.fetch("after_state"))
      expect(post_041010_after).to be_an(Array)
      expect(post_041010_after.dig(0, "state")).to include(
        "creation_request_fingerprint",
        "creation_result"
      )
      expect(database.query_value(<<~SQL)).to eq("O")
        SELECT tgenabled
        FROM pg_trigger
        WHERE tgrelid = 'public.catalog_price_versions'::regclass
          AND tgname = 'catalog_price_versions_history_protected'
      SQL

      database.migrate!(target: "20261204105000")

      expect(database.query_value(<<~SQL)).to eq(fixture.fetch(:actor_id))
        SELECT created_by_actor_id::text
        FROM public.catalog_price_versions
        WHERE id = '#{fixture.fetch(:price_id)}'::uuid
      SQL
      expect(database.query_value(<<~SQL)).to eq("O")
        SELECT tgenabled
        FROM pg_trigger
        WHERE tgrelid = 'public.catalog_price_versions'::regclass
          AND tgname = 'catalog_price_versions_history_protected'
      SQL
    end
  end

  it "preserves and verifies the genuine 031110 object envelope" do
    DisposableMigrationDatabase.open do |database|
      database.migrate!(target: "20261203111000")
      fixture = install_retained_price(database, append_audit: false, create_price: false)
      authorization = install_runtime_authorizations(database, retained: fixture)
      runtime_role = install_pre_1060_runtime_role(database)
      grant_legacy_catalog_runtime(database, runtime_role:)
      create_price_through_pre_1050_supported_runtime(
        database,
        fixture:,
        authorization:,
        runtime_role:
      )
      event_before = creation_event_metadata(database, fixture)

      expect(JSON.parse(event_before.fetch("before_state"))).to be_nil
      legacy_after_state = JSON.parse(event_before.fetch("after_state"))
      expect(legacy_after_state).to be_a(Hash)
      expect(legacy_after_state).not_to include(
        "creation_request_fingerprint",
        "creation_result",
        "created_by_actor_id"
      )

      database.migrate!(target: PRE_ACTOR_MIGRATION_VERSION)
      database.migrate!(target: "20261204105000")

      expect(creation_event_metadata(database, fixture)).to eq(event_before)
      expect(database.query_value(<<~SQL)).to eq(fixture.fetch(:actor_id))
        SELECT created_by_actor_id::text
        FROM public.catalog_price_versions
        WHERE id = '#{fixture.fetch(:price_id)}'::uuid
      SQL
    end
  end

  it "retains an unverified historical creator as NULL when creation evidence is absent" do
    DisposableMigrationDatabase.open do |database|
      database.migrate!(target: PRE_ACTOR_MIGRATION_VERSION)
      fixture = install_retained_price(database, append_audit: false)
      price_before = database.query_value(<<~SQL)
        SELECT (to_jsonb(prices) - 'created_by_actor_id')::text
        FROM public.catalog_price_versions AS prices
        WHERE id = '#{fixture.fetch(:price_id)}'::uuid
      SQL

      database.migrate!(target: "20261204105000")

      expect(database.query_value(<<~SQL)).to eq(price_before)
        SELECT (to_jsonb(prices) - 'created_by_actor_id')::text
        FROM public.catalog_price_versions AS prices
        WHERE id = '#{fixture.fetch(:price_id)}'::uuid
      SQL
      expect(database.query_value(<<~SQL)).to be_nil
        SELECT created_by_actor_id::text
        FROM public.catalog_price_versions
        WHERE id = '#{fixture.fetch(:price_id)}'::uuid
      SQL
    end
  end

  it "preserves an edited retained Price's current values and original replay evidence" do
    DisposableMigrationDatabase.open do |database|
      database.migrate!(target: PRE_ACTOR_MIGRATION_VERSION)
      fixture = install_retained_price(database, edited: true)
      price_before = database.query_rows(<<~SQL)
        SELECT amount_minor::text, effective_from::text,
               creation_request_fingerprint, creation_result::text
        FROM public.catalog_price_versions
        WHERE id = '#{fixture.fetch(:price_id)}'::uuid
      SQL

      database.migrate!(target: "20261204105000")

      expect(database.query_rows(<<~SQL)).to eq(price_before)
        SELECT amount_minor::text, effective_from::text,
               creation_request_fingerprint, creation_result::text
        FROM public.catalog_price_versions
        WHERE id = '#{fixture.fetch(:price_id)}'::uuid
      SQL
      expect(database.query_value(<<~SQL)).to be_nil
        SELECT created_by_actor_id::text
        FROM public.catalog_price_versions
        WHERE id = '#{fixture.fetch(:price_id)}'::uuid
      SQL
    end
  end

  it "rejects fabricated actor, Session, assurance, role, and actor/session association" do
    DisposableMigrationDatabase.open do |database|
      database.migrate!(target: PRE_ACTOR_MIGRATION_VERSION)
      fixture = install_retained_price(database, append_audit: false)
      fabricated_actor_id = SecureRandom.uuid
      database.execute(
        <<~SQL,
          INSERT INTO public.users (
            id, organization_id, username, status, encrypted_password, failed_attempts,
            lock_version, created_at, updated_at
          ) VALUES ($1::uuid, $2::uuid, $3, 'active', 'migration-proof', 0, 0, now(), now())
        SQL
        [
          fabricated_actor_id,
          fixture.fetch(:organization_id),
          "fabricated-#{fabricated_actor_id}"
        ]
      )
      fabricated_session_id = append_creation_event(
        database,
        price_id: fixture.fetch(:price_id),
        actor_id: fabricated_actor_id,
        organization_id: fixture.fetch(:organization_id),
        brand_id: fixture.fetch(:brand_id),
        branch_id: fixture.fetch(:branch_id),
        request_id: fixture.fetch(:request_id)
      )
      expect(database.query_value(<<~SQL)).to eq("0")
        SELECT count(*)
        FROM public.authentication_sessions
        WHERE id = '#{fabricated_session_id}'::uuid
          AND user_id = '#{fabricated_actor_id}'::uuid
      SQL
      fabricated_metadata = creation_event_metadata(database, fixture)
      expect(database.query_value(<<~SQL)).to eq("0")
        SELECT count(*)
        FROM public.session_mfa_assurances
        WHERE id = '#{fabricated_metadata.fetch("assurance_reference")}'::uuid
      SQL
      expect(database.query_value(<<~SQL)).to eq("0")
        SELECT count(*)
        FROM public.role_assignments
        WHERE id = '#{fabricated_metadata.fetch("role_assignment_reference")}'::uuid
          AND user_id = '#{fabricated_actor_id}'::uuid
      SQL

      database.migrate!(target: "20261204105000")

      expect(database.query_value(<<~SQL)).to be_nil
        SELECT created_by_actor_id::text
        FROM public.catalog_price_versions
        WHERE id = '#{fixture.fetch(:price_id)}'::uuid
      SQL
    end
  end

  it "rejects evidence fabricated by an actually provisioned runtime principal before 1060" do
    DisposableMigrationDatabase.open do |provisioned_database|
      provisioned_database.migrate!(target: FINAL_POS_2C_MIGRATION_VERSION)
      runtime_role = apply_security_provisioning(provisioned_database).fetch(:runtime)

      DisposableMigrationDatabase.open do |historical_database|
        historical_database.migrate!(target: PRE_ACTOR_MIGRATION_VERSION)
        grant_pre_1060_generic_append(historical_database, runtime_role:)
        fixture = install_retained_price(historical_database, append_audit: false)
        fabricated_actor_id = SecureRandom.uuid
        historical_database.execute(
          <<~SQL,
            INSERT INTO public.users (
              id, organization_id, username, status, encrypted_password, failed_attempts,
              lock_version, created_at, updated_at
            ) VALUES ($1::uuid, $2::uuid, $3, 'active', 'migration-proof', 0, 0, now(), now())
          SQL
          [
            fabricated_actor_id,
            fixture.fetch(:organization_id),
            "provisioned-fabricator-#{fabricated_actor_id}"
          ]
        )
        historical_database.execute_as(
          runtime_role,
          generic_creation_append_sql(
            historical_database,
            fixture.merge(actor_id: fabricated_actor_id)
          )
        )

        expect(historical_database.query_value(<<~SQL)).to eq(fabricated_actor_id)
          SELECT actor_user_id::text
          FROM public.organization_audit_events
          WHERE target_id = '#{fixture.fetch(:price_id)}'::uuid
        SQL
        historical_database.migrate!(target: "20261204105000")
        expect(historical_database.query_value(<<~SQL)).to be_nil
          SELECT created_by_actor_id::text
          FROM public.catalog_price_versions
          WHERE id = '#{fixture.fetch(:price_id)}'::uuid
        SQL
      end
    end
  end

  it "does not attribute conflicting or inexact candidate events" do
    DisposableMigrationDatabase.open do |database|
      database.migrate!(target: PRE_ACTOR_MIGRATION_VERSION)
      fixture = install_retained_price(database)
      conflicting_actor_id = SecureRandom.uuid
      database.execute(
        <<~SQL,
          INSERT INTO public.users (
            id, organization_id, username, status, encrypted_password, failed_attempts,
            lock_version, created_at, updated_at
          ) VALUES ($1::uuid, $2::uuid, $3, 'active', 'migration-proof', 0, 0, now(), now())
        SQL
        [ conflicting_actor_id, fixture.fetch(:organization_id), "conflict-#{conflicting_actor_id}" ]
      )
      append_creation_event(
        database,
        price_id: fixture.fetch(:price_id),
        actor_id: conflicting_actor_id,
        organization_id: fixture.fetch(:organization_id),
        brand_id: fixture.fetch(:brand_id),
        branch_id: fixture.fetch(:branch_id),
        request_id: fixture.fetch(:request_id),
        stable_key: "catalog.price.create/#{fixture.fetch(:price_id)}/duplicate-candidate"
      )
      events_before = retained_price_events(database, fixture)

      database.migrate!(target: "20261204105000")

      expect(retained_price_events(database, fixture)).to eq(events_before)
      expect(database.query_value(<<~SQL)).to be_nil
        SELECT created_by_actor_id::text
        FROM public.catalog_price_versions
        WHERE id = '#{fixture.fetch(:price_id)}'::uuid
      SQL
    end
  end

  it "classifies multiple inexact retained Prices deterministically without changing evidence" do
    DisposableMigrationDatabase.open do |database|
      database.migrate!(target: PRE_ACTOR_MIGRATION_VERSION)
      first = install_retained_price(database)
      second = install_retained_price(database)
      events_before = database.query_rows(
        "SELECT * FROM public.organization_audit_events ORDER BY id"
      )

      database.migrate!(target: "20261204105000")

      expect(database.query_rows(
        "SELECT * FROM public.organization_audit_events ORDER BY id"
      )).to eq(events_before)
      expect(database.query_value(<<~SQL)).to eq("2")
        SELECT count(*)
        FROM public.catalog_price_versions
        WHERE id IN ('#{first.fetch(:price_id)}'::uuid, '#{second.fetch(:price_id)}'::uuid)
          AND created_by_actor_id IS NULL
      SQL
      expect(actor_column_count(database)).to eq("1")
      expect(database.query_value(
        "SELECT to_regclass('pg_temp.catalog_price_creation_backfill_1050')::text"
      )).to be_nil
      expect_sqlstate("23514") do
        database.execute(<<~SQL)
          UPDATE public.catalog_price_versions
          SET creation_result = creation_result || '{"amount_minor":"99999"}'::jsonb
          WHERE id = '#{first.fetch(:price_id)}'::uuid
        SQL
      end
    end
  end

  it "uses a bounded reconciliation query on a synthetic populated dataset" do
    DisposableMigrationDatabase.open do |database|
      database.migrate!(target: PRE_ACTOR_MIGRATION_VERSION)
      fixture = install_retained_price(database, append_audit: false, create_price: false)
      install_synthetic_history(database, fixture:, price_count: 500, event_count: 2_000)
      plan = JSON.parse(database.query_value(<<~SQL))
        EXPLAIN (ANALYZE, BUFFERS, FORMAT JSON)
        SELECT prices.id
        FROM public.catalog_price_versions AS prices
        ORDER BY prices.id
        LIMIT 1
      SQL

      expect(database.query_value("SELECT count(*) FROM public.catalog_price_versions")).to eq("500")
      expect(database.query_value("SELECT count(*) FROM public.organization_audit_events")).to eq("2000")
      expect(JSON.generate(plan)).not_to include("organization_audit_events")
      plan_root = plan.fetch(0).fetch("Plan")
      plan_scan = plan_root.fetch("Plans").fetch(0)
      expect(plan_root.fetch("Node Type")).to eq("Limit")
      expect(plan_scan.fetch("Relation Name")).to eq("catalog_price_versions")
      started_at = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      result = database.migrate!(target: "20261204105000", allow_failure: true)
      elapsed = Process.clock_gettime(Process::CLOCK_MONOTONIC) - started_at
      expect(result).to be_success
      expect(actor_column_count(database)).to eq("1")
      expect(database.query_value(<<~SQL)).to eq("500")
        SELECT count(*)
        FROM public.catalog_price_versions
        WHERE created_by_actor_id IS NULL
      SQL
      RSpec.configuration.reporter.message(
        format(
          "Price provenance reconciliation: 500 Prices, 2000 Audit events, " \
            "%s -> %s, %s shared hits/%s reads, %.3fs migration transaction",
          plan_root.fetch("Node Type"),
          plan_scan.fetch("Node Type"),
          plan_scan.fetch("Shared Hit Blocks"),
          plan_scan.fetch("Shared Read Blocks"),
          elapsed
        )
      )
    end
  end

  it "holds the Audit evidence lock through populated reconciliation and releases writers on commit" do
    DisposableMigrationDatabase.open do |database|
      database.migrate!(target: PRE_ACTOR_MIGRATION_VERSION)
      fixture = install_retained_price(database, append_audit: false)
      runtime_role = install_pre_1060_runtime_role(database)
      append_sql = generic_creation_append_sql(database, fixture)
      barrier_key = 1_050_187
      install_comment_barrier(database, barrier_key:)

      with_advisory_barrier(database, barrier_key:) do |barrier_connection|
        migration_thread = Thread.new do
          database.migrate!(target: "20261204105000", allow_failure: true)
        end
        migration_pid = wait_for_migration_evidence_lock(database)
        writer_thread = Thread.new { database.execute_as(runtime_role, append_sql) }
        wait_for_blocked_audit_writer(database, excluding_pid: migration_pid)

        expect(retained_price_events(database, fixture)).to be_empty
        release_advisory_barrier(barrier_connection, barrier_key:)

        migration_result = join_thread(migration_thread)
        join_thread(writer_thread)
        expect(migration_result).to be_success
        expect(retained_price_events(database, fixture).length).to eq(1)
        expect(actor_column_count(database)).to eq("1")
        expect(database.query_value(<<~SQL)).to be_nil
          SELECT created_by_actor_id::text
          FROM public.catalog_price_versions
          WHERE id = '#{fixture.fetch(:price_id)}'::uuid
        SQL
      end
    end
  end

  it "blocks an Audit writer through an empty migration and post-1060 rejects a later fabricated Catalog event" do
    DisposableMigrationDatabase.open do |database|
      database.migrate!(target: PRE_ACTOR_MIGRATION_VERSION)
      fixture = install_retained_price(database, append_audit: false, create_price: false)
      runtime_role = install_pre_1060_runtime_role(database)
      append_sql = generic_creation_append_sql(database, fixture)
      barrier_key = 1_050_188
      install_comment_barrier(database, barrier_key:)

      with_advisory_barrier(database, barrier_key:) do |barrier_connection|
        migration_thread = Thread.new do
          database.migrate!(target: "20261204105000", allow_failure: true)
        end
        migration_pid = wait_for_migration_evidence_lock(database)
        writer_thread = Thread.new { database.execute_as(runtime_role, append_sql) }
        wait_for_blocked_audit_writer(database, excluding_pid: migration_pid)

        release_advisory_barrier(barrier_connection, barrier_key:)
        migration_result = join_thread(migration_thread)
        expect(migration_result).to be_success
        join_thread(writer_thread)
      end

      expect(actor_column_count(database)).to eq("1")
      expect(retained_price_events(database, fixture).length).to eq(1)
      database.migrate!(target: FINAL_POS_2C_MIGRATION_VERSION)
      expect_sqlstate("42501") do
        database.execute_as(runtime_role, generic_creation_append_sql(database, fixture))
      end
    end
  end

  it "preserves runtime immutability, authorized creation, actor-bound replay, and Audit enforcement" do
    DisposableMigrationDatabase.open do |database|
      database.migrate!(target: PRE_ACTOR_MIGRATION_VERSION)
      retained = install_retained_price(database, append_audit: false, create_price: false)
      database.migrate!(target: FINAL_POS_2C_MIGRATION_VERSION)
      authorization = install_runtime_authorizations(database, retained:)
      manifest = apply_security_provisioning(database)
      runtime_role = manifest.fetch(:runtime)
      runtime_price = runtime_price_evidence(retained:, actor_id: retained.fetch(:actor_id))

      database.execute_as(
        runtime_role,
        authorized_price_create_sql(retained:, authorization:, runtime_price:)
      )
      expect(database.query_value(<<~SQL)).to eq("1")
        SELECT count(*)
        FROM public.catalog_price_versions
        WHERE id = '#{runtime_price.fetch(:price_id)}'::uuid
          AND created_by_actor_id = '#{retained.fetch(:actor_id)}'::uuid
      SQL
      expect(database.query_value(<<~SQL)).to eq("1")
        SELECT count(*)
        FROM public.organization_audit_events
        WHERE organization_id = '#{retained.fetch(:organization_id)}'::uuid
          AND actor_user_id = '#{retained.fetch(:actor_id)}'::uuid
          AND target_id = '#{runtime_price.fetch(:price_id)}'::uuid
          AND idempotency_key = '#{runtime_price.fetch(:stable_key)}'
      SQL

      database.execute_as(
        runtime_role,
        authorized_price_replay_sql(retained:, authorization:, runtime_price:)
      )
      cross_actor_receipts = database.execute_as(runtime_role, <<~SQL).getvalue(0, 0)
        SELECT count(*)
        FROM public.audit_evidence_find_catalog_append_receipt(
          '#{retained.fetch(:organization_id)}'::uuid,
          '#{authorization.dig(:second_actor, :actor_id)}'::uuid,
          'catalog.price_version'::varchar,
          '#{runtime_price.fetch(:price_id)}'::uuid,
          'price_create'::varchar,
          '#{runtime_price.fetch(:stable_key)}'::varchar
        )
      SQL
      expect(cross_actor_receipts).to eq("0")

      expect_sqlstate("23514") do
        database.execute_as(
          runtime_role,
          forbidden_replay_metadata_update_sql(
            retained: retained.merge(price_id: runtime_price.fetch(:price_id)),
            authorization:
          )
        )
      end
      retained_result = database.query_value(<<~SQL)
        SELECT creation_result::text
        FROM public.catalog_price_versions
        WHERE id = '#{runtime_price.fetch(:price_id)}'::uuid
      SQL
      expect(JSON.parse(retained_result)).to eq(runtime_price.fetch(:result))
      migration_capabilities = database.execute_as(runtime_role, <<~SQL).first
        SELECT
          to_regclass('pg_temp.catalog_price_creation_backfill_1050')::text AS temporary_table,
          count(*) FILTER (WHERE proname LIKE '%1050%')::text AS migration_function_count
        FROM pg_proc
      SQL
      expect(migration_capabilities).to eq(
        "temporary_table" => nil,
        "migration_function_count" => "0"
      )
    end
  end

  def expect_provenance_failure(result, fixture)
    expect(result).not_to be_success
    expect("#{result.stdout}\n#{result.stderr}").to include(
      "Price 1050 cannot prove historical actor provenance for retained Price " \
        "#{fixture.fetch(:price_id)}; Owner-approved reconciliation is required"
    )
  end

  def actor_column_count(database)
    database.query_value(<<~SQL)
      SELECT count(*)
      FROM information_schema.columns
      WHERE table_schema = 'public'
        AND table_name = 'catalog_price_versions'
        AND column_name = 'created_by_actor_id'
    SQL
  end

  def retained_price_row(database, fixture)
    database.query_rows(
      "SELECT * FROM public.catalog_price_versions WHERE id = " \
        "'#{fixture.fetch(:price_id)}'::uuid"
    )
  end

  def retained_price_events(database, fixture)
    database.query_rows(<<~SQL)
      SELECT *
      FROM public.organization_audit_events
      WHERE organization_id = '#{fixture.fetch(:organization_id)}'::uuid
        AND target_id = '#{fixture.fetch(:price_id)}'::uuid
      ORDER BY id
    SQL
  end

  def creation_event_metadata(database, fixture)
    JSON.parse(database.query_value(<<~SQL))
      SELECT metadata::text
      FROM public.organization_audit_events
      WHERE organization_id = '#{fixture.fetch(:organization_id)}'::uuid
        AND target_id = '#{fixture.fetch(:price_id)}'::uuid
        AND metadata->>'operation' = 'price_create'
      ORDER BY id
      LIMIT 1
    SQL
  end

  def price_history_trigger_definition(database)
    database.query_value(<<~SQL)
      SELECT pg_get_triggerdef(oid, true)
      FROM pg_trigger
      WHERE tgrelid = 'public.catalog_price_versions'::regclass
        AND tgname = 'catalog_price_versions_history_protected'
    SQL
  end

  def price_migration_security_state(database)
    database.query_rows(<<~SQL)
      SELECT 'relation', classes.relname, owners.rolname,
             COALESCE(array_to_string(classes.relacl, ','), '')
      FROM pg_class AS classes
      JOIN pg_roles AS owners ON owners.oid = classes.relowner
      WHERE classes.relnamespace = 'public'::regnamespace
        AND classes.relname IN (
          'catalog_price_versions',
          'organization_audit_event_catalog',
          'organization_audit_events'
        )
      UNION ALL
      SELECT 'function', procedures.proname, owners.rolname,
             COALESCE(array_to_string(procedures.proacl, ','), '')
      FROM pg_proc AS procedures
      JOIN pg_roles AS owners ON owners.oid = procedures.proowner
      WHERE procedures.pronamespace = 'public'::regnamespace
        AND procedures.proname IN (
          'audit_evidence_find_catalog_append_receipt',
          'catalog_complete_runtime_mutation',
          'catalog_guard_runtime_mutation',
          'catalog_protect_price_version_history',
          'catalog_validate_price_creation_integrity'
        )
      ORDER BY 1, 2, 3, 4
    SQL
  end

  def install_pre_1060_runtime_role(database)
    suffix = database.name.split("_").last.first(8)
    manifest = Platform::DatabaseSecurity::Infrastructure::RoleManifest.new(
      prefix: "afm_#{suffix}_pre1060"
    )
    runtime_role = manifest.fetch(:runtime)
    database.track_owned_roles!(runtime_role)
    database.execute(<<~SQL)
      CREATE ROLE #{PG::Connection.quote_ident(runtime_role)} NOLOGIN NOSUPERUSER
        NOCREATEDB NOCREATEROLE NOINHERIT NOREPLICATION NOBYPASSRLS;
      GRANT USAGE ON SCHEMA public TO #{PG::Connection.quote_ident(runtime_role)};
      GRANT EXECUTE ON FUNCTION public.audit_evidence_append_organization_event(
        uuid, uuid, uuid, varchar, varchar, varchar, varchar, smallint,
        timestamptz, uuid, uuid, uuid, uuid, varchar, uuid, varchar, jsonb
      ) TO #{PG::Connection.quote_ident(runtime_role)};
    SQL
    runtime_role
  end

  def install_synthetic_history(database, fixture:, price_count:, event_count:)
    effective_from = "2026-12-10T03:04:05.123456Z"
    database.execute(<<~SQL)
      DO $prices$
      DECLARE
        sequence_number integer;
        price_id uuid;
        request_id varchar;
        amount_minor bigint;
        creation_result jsonb;
        creation_fingerprint varchar;
      BEGIN
        FOR sequence_number IN 1..#{price_count}
        LOOP
          price_id := gen_random_uuid();
          request_id := 'pr187-benchmark-price-' || sequence_number;
          amount_minor := 10000 + sequence_number;
          creation_result := jsonb_build_object(
            'id', price_id::text,
            'organization_id', '#{fixture.fetch(:organization_id)}',
            'brand_id', '#{fixture.fetch(:brand_id)}',
            'branch_id', '#{fixture.fetch(:branch_id)}',
            'variant_id', '#{fixture.fetch(:variant_id)}',
            'creation_request_id', request_id,
            'amount_minor', amount_minor::text,
            'currency_code', 'VND',
            'lifecycle_status', 'draft',
            'effective_from', '#{effective_from}',
            'effective_until', NULL,
            'submitted_at', NULL,
            'published_at', NULL,
            'cancelled_at', NULL,
            'publication_decision_reference', NULL,
            'lock_version', 0
          );
          creation_fingerprint := encode(sha256(convert_to(concat_ws(chr(31),
            amount_minor::text,
            '#{fixture.fetch(:branch_id)}',
            '#{fixture.fetch(:brand_id)}',
            '#{effective_from}',
            '<null>',
            '#{fixture.fetch(:organization_id)}',
            '#{fixture.fetch(:variant_id)}'
          ), 'UTF8')), 'hex');
          INSERT INTO public.catalog_price_versions (
            id, organization_id, brand_id, branch_id, variant_id, creation_request_id,
            amount_minor, currency_code, lifecycle_status, effective_from,
            lock_version, created_at, updated_at, creation_request_fingerprint, creation_result
          ) VALUES (
            price_id,
            '#{fixture.fetch(:organization_id)}'::uuid,
            '#{fixture.fetch(:brand_id)}'::uuid,
            '#{fixture.fetch(:branch_id)}'::uuid,
            '#{fixture.fetch(:variant_id)}'::uuid,
            request_id,
            amount_minor,
            'VND',
            'draft',
            '#{effective_from}'::timestamptz,
            0,
            now(),
            now(),
            creation_fingerprint,
            creation_result
          );
        END LOOP;
      END;
      $prices$;

      DO $events$
      DECLARE
        sequence_number integer;
        event_id uuid;
        before_state varchar := 'null';
        after_state varchar := '{}';
      BEGIN
        FOR sequence_number IN 1..#{event_count}
        LOOP
          event_id := gen_random_uuid();
          PERFORM * FROM public.audit_evidence_append_organization_event(
            event_id,
            '#{fixture.fetch(:organization_id)}'::uuid,
            '#{PRICE_REGISTRATION_ID}'::uuid,
            'security_critical'::varchar,
            'catalog.commercial_administration'::varchar,
            ('pr187-benchmark-event-' || sequence_number)::varchar,
            'catalog.price_version.changed'::varchar,
            2::smallint,
            now(),
            '#{fixture.fetch(:actor_id)}'::uuid,
            gen_random_uuid(),
            gen_random_uuid(),
            NULL::uuid,
            'catalog.price_version'::varchar,
            gen_random_uuid(),
            'succeeded'::varchar,
            jsonb_build_object(
              'operation', 'price_create',
              'brand_reference', '#{fixture.fetch(:brand_id)}',
              'branch_reference', '#{fixture.fetch(:branch_id)}',
              'capability', 'catalog.price.manage',
              'assurance_reference', gen_random_uuid()::text,
              'role_assignment_reference', gen_random_uuid()::text,
              'mutation_attempt_id', event_id::text,
              'before_state', before_state,
              'before_state_digest', encode(sha256(convert_to(before_state, 'UTF8')), 'hex'),
              'after_state', after_state,
              'after_state_digest', encode(sha256(convert_to(after_state, 'UTF8')), 'hex'),
              'reason', 'none'
            )
          );
        END LOOP;
      END;
      $events$;

      ANALYZE public.catalog_price_versions;
      ANALYZE public.organization_audit_events;
    SQL
  end


  def grant_pre_1060_generic_append(database, runtime_role:)
    database.execute(<<~SQL)
      GRANT USAGE ON SCHEMA public TO #{PG::Connection.quote_ident(runtime_role)};
      GRANT EXECUTE ON FUNCTION public.audit_evidence_append_organization_event(
        uuid, uuid, uuid, varchar, varchar, varchar, varchar, smallint,
        timestamptz, uuid, uuid, uuid, uuid, varchar, uuid, varchar, jsonb
      ) TO #{PG::Connection.quote_ident(runtime_role)};
    SQL
  end

  def grant_legacy_catalog_runtime(database, runtime_role:)
    open_signature = if request_bound_open_function?(database)
      "varchar, varchar, uuid, uuid, uuid, uuid, uuid, uuid, uuid, uuid, uuid, varchar"
    else
      "varchar, varchar, uuid, uuid, uuid, uuid, uuid, uuid, uuid, uuid, uuid"
    end
    database.execute(<<~SQL)
      GRANT INSERT, UPDATE, SELECT ON public.catalog_price_versions
        TO #{PG::Connection.quote_ident(runtime_role)};
      GRANT EXECUTE ON FUNCTION
        public.catalog_open_runtime_mutation(#{open_signature}),
        public.catalog_lock_runtime_authorization(uuid),
        public.catalog_runtime_mutation_evidence(uuid),
        public.catalog_complete_runtime_mutation(uuid, uuid)
        TO #{PG::Connection.quote_ident(runtime_role)};
    SQL
  end

  def create_price_through_pre_1050_supported_runtime(
    database, fixture:, authorization:, runtime_role:
  )
    original_result = fixture.fetch(:original_result)
    correlation_id = SecureRandom.uuid
    replay_argument = if request_bound_open_function?(database)
      ", #{sql_literal(fixture.fetch(:request_id))}::varchar"
    else
      ""
    end
    database.execute_as(runtime_role, <<~SQL)
      DO $legacy$
      DECLARE
        context_id uuid;
        event_id uuid;
        evidence record;
      BEGIN
        context_id := public.catalog_open_runtime_mutation(
          'price_create',
          #{sql_literal(authorization.fetch(:session_secret))}::varchar,
          '#{fixture.fetch(:organization_id)}'::uuid,
          '#{fixture.fetch(:brand_id)}'::uuid,
          '#{fixture.fetch(:branch_id)}'::uuid,
          '#{fixture.fetch(:actor_id)}'::uuid,
          '#{authorization.fetch(:session_id)}'::uuid,
          '#{correlation_id}'::uuid,
          '#{authorization.fetch(:assurance_id)}'::uuid,
          '#{authorization.fetch(:role_assignment_id)}'::uuid,
          NULL::uuid#{replay_argument}
        );
        PERFORM public.catalog_lock_runtime_authorization(context_id);
        INSERT INTO public.catalog_price_versions (
          id, organization_id, brand_id, branch_id, variant_id, creation_request_id,
          amount_minor, currency_code, lifecycle_status, effective_from, effective_until,
          submitted_at, published_at, cancelled_at, publication_decision_reference,
          lock_version, created_at, updated_at, creation_request_fingerprint, creation_result
        ) VALUES (
          '#{fixture.fetch(:price_id)}'::uuid,
          '#{fixture.fetch(:organization_id)}'::uuid,
          '#{fixture.fetch(:brand_id)}'::uuid,
          '#{fixture.fetch(:branch_id)}'::uuid,
          '#{fixture.fetch(:variant_id)}'::uuid,
          #{sql_literal(fixture.fetch(:request_id))}::varchar,
          #{fixture.fetch(:original_amount_minor)}::bigint,
          'VND',
          'draft',
          '#{fixture.fetch(:original_effective_from)}'::timestamptz,
          NULL,
          NULL,
          NULL,
          NULL,
          NULL,
          0,
          now(),
          now(),
          '#{actor_free_fingerprint(original_result)}',
          #{sql_literal(JSON.generate(original_result))}::jsonb
        );
        SELECT * INTO STRICT evidence
        FROM public.catalog_runtime_mutation_evidence(context_id);
        SELECT appended.event_id INTO STRICT event_id
        FROM public.audit_evidence_append_organization_event(
          context_id,
          '#{fixture.fetch(:organization_id)}'::uuid,
          '#{PRICE_REGISTRATION_ID}'::uuid,
          'security_critical'::varchar,
          'catalog.commercial_administration'::varchar,
          evidence.stable_attempt_key,
          'catalog.price_version.changed'::varchar,
          2::smallint,
          now(),
          '#{fixture.fetch(:actor_id)}'::uuid,
          '#{authorization.fetch(:session_id)}'::uuid,
          '#{correlation_id}'::uuid,
          NULL::uuid,
          'catalog.price_version'::varchar,
          '#{fixture.fetch(:price_id)}'::uuid,
          'succeeded'::varchar,
          jsonb_build_object(
            'operation', 'price_create',
            'brand_reference', '#{fixture.fetch(:brand_id)}',
            'branch_reference', '#{fixture.fetch(:branch_id)}',
            'capability', 'catalog.price.manage',
            'assurance_reference', '#{authorization.fetch(:assurance_id)}',
            'role_assignment_reference', '#{authorization.fetch(:role_assignment_id)}',
            'mutation_attempt_id', context_id::text,
            'before_state', evidence.before_state,
            'before_state_digest', evidence.before_state_digest,
            'after_state', evidence.after_state,
            'after_state_digest', evidence.after_state_digest,
            'reason', 'none'
          )
        ) AS appended;
        PERFORM public.catalog_complete_runtime_mutation(context_id, event_id);
      END;
      $legacy$;
    SQL
  end

  def request_bound_open_function?(database)
    database.query_value(<<~SQL) == "true"
      SELECT (
        to_regprocedure(
          'public.catalog_open_runtime_mutation(varchar,varchar,uuid,uuid,uuid,uuid,uuid,uuid,uuid,uuid,uuid,varchar)'
        ) IS NOT NULL
      )::text
    SQL
  end

  def generic_creation_append_sql(database, fixture)
    event_id = SecureRandom.uuid
    session_id = SecureRandom.uuid
    correlation_id = SecureRandom.uuid
    before_state, after_state = creation_event_envelope(
      database,
      price_id: fixture.fetch(:price_id)
    )
    if after_state.nil?
      before_state = JSON.generate(
        [
          {
            "table_name" => "catalog_price_versions",
            "target_type" => "catalog.price_version",
            "target_id" => fixture.fetch(:price_id),
            "state" => nil
          }
        ]
      )
      after_state = JSON.generate(
        [
          {
            "table_name" => "catalog_price_versions",
            "target_type" => "catalog.price_version",
            "target_id" => fixture.fetch(:price_id),
            "state" => { "id" => fixture.fetch(:price_id) }
          }
        ]
      )
    end
    metadata = {
      "operation" => "price_create",
      "brand_reference" => fixture.fetch(:brand_id),
      "branch_reference" => fixture.fetch(:branch_id),
      "capability" => "catalog.price.manage",
      "assurance_reference" => SecureRandom.uuid,
      "role_assignment_reference" => SecureRandom.uuid,
      "mutation_attempt_id" => event_id,
      "before_state" => before_state,
      "before_state_digest" => Digest::SHA256.hexdigest(before_state),
      "after_state" => after_state,
      "after_state_digest" => Digest::SHA256.hexdigest(after_state),
      "reason" => "none"
    }
    <<~SQL
      SELECT * FROM public.audit_evidence_append_organization_event(
        '#{event_id}'::uuid,
        '#{fixture.fetch(:organization_id)}'::uuid,
        '#{PRICE_REGISTRATION_ID}'::uuid,
        'security_critical'::varchar,
        'catalog.commercial_administration'::varchar,
        #{sql_literal("catalog.price.create/#{fixture.fetch(:price_id)}/#{fixture.fetch(:request_id)}")}::varchar,
        'catalog.price_version.changed'::varchar,
        2::smallint,
        now(),
        '#{fixture.fetch(:actor_id)}'::uuid,
        '#{session_id}'::uuid,
        '#{correlation_id}'::uuid,
        NULL::uuid,
        'catalog.price_version'::varchar,
        '#{fixture.fetch(:price_id)}'::uuid,
        'succeeded'::varchar,
        #{sql_literal(JSON.generate(metadata))}::jsonb
      );
    SQL
  end

  def install_comment_barrier(database, barrier_key:)
    database.execute(<<~SQL)
      CREATE FUNCTION public.pr187_pause_after_evidence_lock()
      RETURNS event_trigger
      LANGUAGE plpgsql
      AS $function$
      BEGIN
        PERFORM pg_advisory_xact_lock(#{barrier_key});
      END;
      $function$;
      CREATE EVENT TRIGGER pr187_pause_after_evidence_lock
      ON ddl_command_end
      WHEN TAG IN ('COMMENT')
      EXECUTE FUNCTION public.pr187_pause_after_evidence_lock();
    SQL
  end

  def with_advisory_barrier(database, barrier_key:)
    database.with_sql_connection do |connection|
      connection.exec_params("SELECT pg_advisory_lock($1)", [ barrier_key ])
      yield connection
    ensure
      connection.exec("SELECT pg_advisory_unlock_all()") if connection
    end
  end

  def release_advisory_barrier(connection, barrier_key:)
    released = connection.exec_params(
      "SELECT pg_advisory_unlock($1)::text",
      [ barrier_key ]
    ).getvalue(0, 0)
    expect(released).to eq("true")
  end

  def wait_for_migration_evidence_lock(database)
    wait_for_database_condition do
      database.query_value(<<~SQL)
        SELECT (
          SELECT granted.pid::text
          FROM pg_locks AS granted
          JOIN pg_locks AS waiting
            ON waiting.pid = granted.pid
           AND waiting.locktype = 'advisory'
           AND NOT waiting.granted
          WHERE granted.locktype = 'relation'
            AND granted.relation = 'public.organization_audit_events'::regclass
            AND granted.mode = 'ShareLock'
            AND granted.granted
          LIMIT 1
        )
      SQL
    end.to_i
  end

  def wait_for_blocked_audit_writer(database, excluding_pid:)
    wait_for_database_condition do
      database.query_value(<<~SQL)
        SELECT (
          SELECT locks.pid::text
          FROM pg_locks AS locks
          WHERE locks.locktype = 'relation'
            AND locks.relation = 'public.organization_audit_events'::regclass
            AND locks.mode = 'RowExclusiveLock'
            AND NOT locks.granted
            AND locks.pid <> #{excluding_pid}
          LIMIT 1
        )
      SQL
    end.to_i
  end

  def wait_for_database_condition
    Timeout.timeout(10) do
      loop do
        value = yield
        return value if value

        sleep 0.02
      end
    end
  end

  def join_thread(thread)
    Timeout.timeout(15) do
      thread.join
      thread.value
    end
  end

  def install_retained_price(
    database, edited: false, actor_id: SecureRandom.uuid, references: nil, catalog: nil,
    original_amount_minor: 31_000, original_effective_until: nil, append_audit: true,
    create_price: true
  )
    references ||= database.insert_reference_fixture
    category_id = catalog&.fetch(:category_id) || SecureRandom.uuid
    product_id = catalog&.fetch(:product_id) || SecureRandom.uuid
    variant_id = catalog&.fetch(:variant_id) || SecureRandom.uuid
    price_id = SecureRandom.uuid
    request_id = "retained-price-#{SecureRandom.hex(12)}"
    edited_amount_minor = 47_000
    original_effective_from = "2026-12-10T03:04:05.123456Z"
    edited_effective_from = "2026-12-20T03:04:05.123456Z"
    original_result = {
      "id" => price_id,
      "organization_id" => references.fetch(:organization_id),
      "brand_id" => references.fetch(:brand_id),
      "branch_id" => references.fetch(:branch_id),
      "variant_id" => variant_id,
      "creation_request_id" => request_id,
      "amount_minor" => original_amount_minor.to_s,
      "currency_code" => "VND",
      "lifecycle_status" => "draft",
      "effective_from" => original_effective_from,
      "effective_until" => original_effective_until,
      "submitted_at" => nil,
      "published_at" => nil,
      "cancelled_at" => nil,
      "publication_decision_reference" => nil,
      "lock_version" => 0
    }
    original_fingerprint = actor_free_fingerprint(original_result)

    database.execute(
      <<~SQL,
        INSERT INTO public.users (
          id, organization_id, username, status, encrypted_password, failed_attempts,
          lock_version, created_at, updated_at
        ) VALUES ($1::uuid, $2::uuid, $3, 'active', 'migration-proof', 0, 0, now(), now())
      SQL
      [ actor_id, references.fetch(:organization_id), "retained-#{actor_id}" ]
    )
    unless catalog
      database.execute(<<~SQL, [ category_id, references.fetch(:brand_id) ])
        INSERT INTO public.categories (
          id, brand_id, code, name, position, lifecycle_status, lock_version, created_at, updated_at
        ) VALUES ($1::uuid, $2::uuid, 'RETAINED', 'Retained', 0, 'draft', 0, now(), now());
      SQL
      database.execute(<<~SQL, [ product_id, references.fetch(:brand_id), category_id ])
        INSERT INTO public.products (
          id, brand_id, category_id, code, name, lifecycle_status, lock_version, created_at, updated_at
        ) VALUES ($1::uuid, $2::uuid, $3::uuid, 'RETAINED_PRODUCT', 'Retained Product', 'draft', 0, now(), now());
      SQL
      database.execute(<<~SQL, [ variant_id, references.fetch(:brand_id), product_id ])
        INSERT INTO public.product_variants (
          id, brand_id, product_id, code, name, position, lifecycle_status, is_default,
          customer_visible, lock_version, created_at, updated_at
        ) VALUES (
          $1::uuid, $2::uuid, $3::uuid, 'RETAINED_VARIANT', 'Retained Variant', 0,
          'draft', false, false, 0, now(), now()
        );
      SQL
    end
    if create_price
      database.execute(
        <<~SQL,
        INSERT INTO public.catalog_price_versions (
          id, organization_id, brand_id, branch_id, variant_id, creation_request_id,
          amount_minor, currency_code, lifecycle_status, effective_from, effective_until,
          submitted_at, published_at, cancelled_at, publication_decision_reference,
          lock_version, created_at, updated_at, creation_request_fingerprint, creation_result
        ) VALUES (
          $1::uuid, $2::uuid, $3::uuid, $4::uuid, $5::uuid, $6,
          $7::bigint, 'VND', 'draft', $8::timestamptz, $9::timestamptz,
          NULL, NULL, NULL, NULL, 0, now(), now(), $10, $11::jsonb
        )
        SQL
        [
          price_id, references.fetch(:organization_id), references.fetch(:brand_id),
          references.fetch(:branch_id), variant_id, request_id, original_amount_minor,
          original_effective_from, original_effective_until, original_fingerprint,
          JSON.generate(original_result)
        ]
      )
      if append_audit
        append_creation_event(
          database,
          price_id:,
          actor_id:,
          organization_id: references.fetch(:organization_id),
          brand_id: references.fetch(:brand_id),
          branch_id: references.fetch(:branch_id),
          request_id:
        )
      end
      if edited
        database.execute(
          <<~SQL,
            UPDATE public.catalog_price_versions
            SET amount_minor = $2::bigint, effective_from = $3::timestamptz,
                lock_version = lock_version + 1, updated_at = now()
            WHERE id = $1::uuid
          SQL
          [ price_id, edited_amount_minor, edited_effective_from ]
        )
      end
    elsif edited
      raise ArgumentError, "an absent Price cannot be edited"
    end

    references.merge(
      actor_id:,
      category_id:,
      product_id:,
      variant_id:,
      price_id:,
      request_id:,
      original_amount_minor:,
      edited_amount_minor:,
      original_effective_from:,
      edited_effective_from:,
      original_result:
    )
  end

  def append_creation_event(
    database, price_id:, actor_id:, organization_id:, brand_id:, branch_id:, request_id:,
    stable_key: nil
  )
    event_id = SecureRandom.uuid
    session_id = SecureRandom.uuid
    correlation_id = SecureRandom.uuid
    before_state, after_state = creation_event_envelope(database, price_id:)
    metadata = {
      "operation" => "price_create",
      "brand_reference" => brand_id,
      "branch_reference" => branch_id,
      "capability" => "catalog.price.manage",
      "assurance_reference" => SecureRandom.uuid,
      "role_assignment_reference" => SecureRandom.uuid,
      "mutation_attempt_id" => event_id,
      "before_state" => before_state,
      "before_state_digest" => Digest::SHA256.hexdigest(before_state),
      "after_state" => after_state,
      "after_state_digest" => Digest::SHA256.hexdigest(after_state),
      "reason" => "none"
    }
    stable_key ||= "catalog.price.create/#{price_id}/#{request_id}"

    database.execute(
      <<~SQL,
        SELECT * FROM public.audit_evidence_append_organization_event(
          $1::uuid, $2::uuid, $3::uuid, 'security_critical'::varchar,
          'catalog.commercial_administration'::varchar, $4::varchar,
          'catalog.price_version.changed'::varchar, 2::smallint, now(),
          $5::uuid, $6::uuid, $7::uuid, NULL::uuid,
          'catalog.price_version'::varchar, $8::uuid, 'succeeded'::varchar, $9::jsonb
        )
      SQL
      [
        event_id, organization_id, PRICE_REGISTRATION_ID, stable_key,
        actor_id, session_id, correlation_id, price_id, JSON.generate(metadata)
      ]
    )
    session_id
  end

  def creation_event_envelope(database, price_id:)
    before_state = database.query_value(<<~SQL)
      SELECT jsonb_build_array(jsonb_build_object(
        'table_name', 'catalog_price_versions',
        'target_type', 'catalog.price_version',
        'target_id', '#{price_id}'::uuid,
        'state', NULL
      ))::text
    SQL
    after_state = database.query_value(<<~SQL)
      SELECT (
        SELECT jsonb_build_array(jsonb_build_object(
          'table_name', 'catalog_price_versions',
          'target_type', 'catalog.price_version',
          'target_id', prices.id,
          'state', to_jsonb(prices) - ARRAY['created_at', 'updated_at']::text[]
        ))::text
        FROM public.catalog_price_versions AS prices
        WHERE prices.id = '#{price_id}'::uuid
      )
    SQL
    [ before_state, after_state ]
  end

  def install_runtime_authorizations(database, retained:)
    approver_id = SecureRandom.uuid
    second_actor_id = SecureRandom.uuid
    session_id = SecureRandom.uuid
    second_session_id = SecureRandom.uuid
    role_assignment_id = SecureRandom.uuid
    second_role_assignment_id = SecureRandom.uuid
    assurance_id = SecureRandom.uuid
    second_assurance_id = SecureRandom.uuid
    session_secret = SecureRandom.urlsafe_base64(32, padding: false)
    second_session_secret = SecureRandom.urlsafe_base64(32, padding: false)
    organization_id = retained.fetch(:organization_id)
    database.execute(<<~SQL)
      INSERT INTO public.users (
        id, organization_id, username, status, encrypted_password, failed_attempts,
        lock_version, created_at, updated_at
      ) VALUES
        ('#{approver_id}', '#{organization_id}', 'migration-runtime-approver', 'active',
          'migration-proof', 0, 0, now(), now()),
        ('#{second_actor_id}', '#{organization_id}', 'migration-runtime-second', 'active',
          'migration-proof', 0, 0, now(), now());
      INSERT INTO public.authentication_sessions (
        id, user_id, secret_verifier_digest, csrf_verifier_digest, authenticated_at,
        last_seen_at, idle_expires_at, absolute_expires_at, lock_version, created_at, updated_at
      ) VALUES
        ('#{session_id}', '#{retained.fetch(:actor_id)}',
          '#{Digest::SHA256.hexdigest(session_secret)}', '#{Digest::SHA256.hexdigest('csrf-one')}',
          now(), now(), now() + interval '30 minutes', now() + interval '12 hours', 0, now(), now()),
        ('#{second_session_id}', '#{second_actor_id}',
          '#{Digest::SHA256.hexdigest(second_session_secret)}', '#{Digest::SHA256.hexdigest('csrf-two')}',
          now(), now(), now() + interval '30 minutes', now() + interval '12 hours', 0, now(), now());
      INSERT INTO public.role_assignments (
        id, user_id, organization_id, role_code, effective_from, owner_approval_reference,
        approved_by_user_id, lock_version, created_at, updated_at
      ) VALUES
        ('#{role_assignment_id}', '#{retained.fetch(:actor_id)}', '#{organization_id}', 'owner',
          now() - interval '1 hour', '#{SecureRandom.uuid}', '#{approver_id}', 0, now(), now()),
        ('#{second_role_assignment_id}', '#{second_actor_id}', '#{organization_id}', 'owner',
          now() - interval '1 hour', '#{SecureRandom.uuid}', '#{approver_id}', 0, now(), now());
      INSERT INTO public.session_mfa_assurances (
        id, session_id, user_id, organization_id, action_code, factor_class,
        verified_at, expires_at, created_at, updated_at
      ) VALUES
        ('#{assurance_id}', '#{session_id}', '#{retained.fetch(:actor_id)}', '#{organization_id}',
          'catalog.price.manage', 'test', now() - interval '1 minute', now() + interval '10 minutes',
          now(), now()),
        ('#{second_assurance_id}', '#{second_session_id}', '#{second_actor_id}', '#{organization_id}',
          'catalog.price.manage', 'test', now() - interval '1 minute', now() + interval '10 minutes',
          now(), now());
    SQL
    {
      session_id:,
      role_assignment_id:,
      assurance_id:,
      session_secret:,
      second_actor: {
        actor_id: second_actor_id,
        session_id: second_session_id,
        role_assignment_id: second_role_assignment_id,
        assurance_id: second_assurance_id,
        session_secret: second_session_secret
      }
    }
  end

  def apply_security_provisioning(database)
    Platform::RestoreControl::Infrastructure::PostgresqlLedger.new(
      connection_factory: -> { raise "not used" }
    )
    database.execute(Platform::RestoreControl::Infrastructure::PostgresqlSchema::SQL)
    suffix = database.name.split("_").last.first(8)
    manifest = Platform::DatabaseSecurity::Infrastructure::RoleManifest.new(prefix: "afm_#{suffix}")
    database.track_owned_roles!(*manifest.roles.values)
    database.with_sql_connection do |connection|
      Platform::DatabaseSecurity::Infrastructure::Provisioner.new(connection:, manifest:).apply!
      expect(
        Platform::DatabaseSecurity::Infrastructure::Verifier.new(connection:, manifest:).call
      ).to be_success
    end
    manifest
  end

  def runtime_price_evidence(retained:, actor_id:)
    price_id = SecureRandom.uuid
    request_id = "runtime-price-#{SecureRandom.hex(12)}"
    result = {
      "id" => price_id,
      "organization_id" => retained.fetch(:organization_id),
      "brand_id" => retained.fetch(:brand_id),
      "branch_id" => retained.fetch(:branch_id),
      "variant_id" => retained.fetch(:variant_id),
      "created_by_actor_id" => actor_id,
      "creation_request_id" => request_id,
      "amount_minor" => "88000",
      "currency_code" => "VND",
      "lifecycle_status" => "draft",
      "effective_from" => "2026-12-30T10:11:12.123456Z",
      "effective_until" => nil,
      "submitted_at" => nil,
      "published_at" => nil,
      "cancelled_at" => nil,
      "publication_decision_reference" => nil,
      "lock_version" => 0
    }
    {
      price_id:,
      request_id:,
      result:,
      fingerprint: actor_bound_fingerprint(result),
      stable_key: "catalog.price.create/#{price_id}/#{request_id}"
    }
  end

  def authorized_price_create_sql(retained:, authorization:, runtime_price:)
    <<~SQL
      DO $proof$
      DECLARE
        context_id uuid;
        event_id uuid;
      BEGIN
        context_id := public.catalog_open_runtime_mutation(
          'price_create', #{sql_literal(authorization.fetch(:session_secret))}::varchar,
          '#{retained.fetch(:organization_id)}'::uuid, '#{retained.fetch(:brand_id)}'::uuid,
          '#{retained.fetch(:branch_id)}'::uuid, '#{retained.fetch(:actor_id)}'::uuid,
          '#{authorization.fetch(:session_id)}'::uuid, '#{SecureRandom.uuid}'::uuid,
          '#{authorization.fetch(:assurance_id)}'::uuid,
          '#{authorization.fetch(:role_assignment_id)}'::uuid, NULL::uuid,
          #{sql_literal(runtime_price.fetch(:request_id))}::varchar
        );
        PERFORM public.catalog_lock_runtime_authorization(context_id);
        INSERT INTO public.catalog_price_versions (
          id, organization_id, brand_id, branch_id, variant_id, created_by_actor_id,
          creation_request_id, amount_minor, currency_code, lifecycle_status, effective_from,
          creation_request_fingerprint, creation_result, lock_version, created_at, updated_at
        ) VALUES (
          '#{runtime_price.fetch(:price_id)}', '#{retained.fetch(:organization_id)}',
          '#{retained.fetch(:brand_id)}', '#{retained.fetch(:branch_id)}',
          '#{retained.fetch(:variant_id)}', '#{retained.fetch(:actor_id)}',
          #{sql_literal(runtime_price.fetch(:request_id))}, 88000, 'VND', 'draft',
          '2026-12-30T10:11:12.123456Z'::timestamptz,
          '#{runtime_price.fetch(:fingerprint)}',
          #{sql_literal(JSON.generate(runtime_price.fetch(:result)))}::jsonb,
          0, now(), now()
        );
        SELECT appended.event_id INTO STRICT event_id
        FROM public.catalog_append_runtime_audit(context_id, 'migration proof') AS appended;
        PERFORM public.catalog_complete_runtime_mutation(context_id, event_id);
      END;
      $proof$;
    SQL
  end

  def authorized_price_replay_sql(retained:, authorization:, runtime_price:)
    <<~SQL
      DO $proof$
      DECLARE
        context_id uuid;
        event_id uuid;
      BEGIN
        context_id := public.catalog_open_runtime_mutation(
          'price_create', #{sql_literal(authorization.fetch(:session_secret))}::varchar,
          '#{retained.fetch(:organization_id)}'::uuid, '#{retained.fetch(:brand_id)}'::uuid,
          '#{retained.fetch(:branch_id)}'::uuid, '#{retained.fetch(:actor_id)}'::uuid,
          '#{authorization.fetch(:session_id)}'::uuid, '#{SecureRandom.uuid}'::uuid,
          '#{authorization.fetch(:assurance_id)}'::uuid,
          '#{authorization.fetch(:role_assignment_id)}'::uuid, NULL::uuid,
          #{sql_literal(runtime_price.fetch(:request_id))}::varchar
        );
        PERFORM public.catalog_lock_runtime_authorization(context_id);
        SELECT receipts.event_id INTO STRICT event_id
        FROM public.audit_evidence_find_catalog_append_receipt(
          '#{retained.fetch(:organization_id)}'::uuid, '#{retained.fetch(:actor_id)}'::uuid,
          'catalog.price_version'::varchar, '#{runtime_price.fetch(:price_id)}'::uuid,
          'price_create'::varchar, #{sql_literal(runtime_price.fetch(:stable_key))}::varchar
        ) AS receipts;
        PERFORM public.catalog_complete_runtime_mutation(context_id, event_id);
      END;
      $proof$;
    SQL
  end

  def forbidden_replay_metadata_update_sql(retained:, authorization:)
    <<~SQL
      DO $proof$
      DECLARE
        context_id uuid;
      BEGIN
        context_id := public.catalog_open_runtime_mutation(
          'price_update', #{sql_literal(authorization.fetch(:session_secret))}::varchar,
          '#{retained.fetch(:organization_id)}'::uuid, '#{retained.fetch(:brand_id)}'::uuid,
          '#{retained.fetch(:branch_id)}'::uuid, '#{retained.fetch(:actor_id)}'::uuid,
          '#{authorization.fetch(:session_id)}'::uuid, '#{SecureRandom.uuid}'::uuid,
          '#{authorization.fetch(:assurance_id)}'::uuid,
          '#{authorization.fetch(:role_assignment_id)}'::uuid,
          '#{retained.fetch(:price_id)}'::uuid, NULL::varchar
        );
        PERFORM public.catalog_lock_runtime_authorization(context_id);
        UPDATE public.catalog_price_versions
        SET creation_result = creation_result || jsonb_build_object('amount_minor', '99999')
        WHERE id = '#{retained.fetch(:price_id)}'::uuid;
      END;
      $proof$;
    SQL
  end

  def expect_sqlstate(expected)
    error = nil
    begin
      yield
    rescue PG::Error => caught
      error = caught
    end
    expect(error).to be_a(PG::Error)
    expect(error.result.error_field(PG::Result::PG_DIAG_SQLSTATE)).to eq(expected)
  end

  def sql_literal(value)
    "'#{PG::Connection.escape_string(value.to_s)}'"
  end

  def actor_free_fingerprint(result)
    fingerprint(
      result.fetch("amount_minor"), result.fetch("branch_id"), result.fetch("brand_id"),
      result.fetch("effective_from"), result.fetch("effective_until"),
      result.fetch("organization_id"), result.fetch("variant_id")
    )
  end

  def actor_bound_fingerprint(result)
    fingerprint(
      result.fetch("amount_minor"), result.fetch("branch_id"), result.fetch("brand_id"),
      result.fetch("created_by_actor_id"), result.fetch("effective_from"),
      result.fetch("effective_until"), result.fetch("organization_id"), result.fetch("variant_id")
    )
  end

  def fingerprint(*values)
    Digest::SHA256.hexdigest(values.map { |value| value.nil? ? "<null>" : value.to_s }.join("\u001F"))
  end
end
