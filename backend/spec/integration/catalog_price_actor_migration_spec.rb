require "rails_helper"
require "digest"
require "json"
require "time"
require_relative "../support/disposable_migration_database"

RSpec.describe "Catalog Price actor migration" do
  self.use_transactional_tests = false

  PRE_ACTOR_MIGRATION_VERSION = "20261204104000"
  FINAL_POS_2C_MIGRATION_VERSION = "20261204106000"
  PRICE_REGISTRATION_ID = "b4000000-0000-4000-8000-000000000107"

  it "upgrades a valid retained Price through 1060 while history protection is active" do
    DisposableMigrationDatabase.open do |database|
      database.migrate!(target: PRE_ACTOR_MIGRATION_VERSION)
      fixture = install_retained_price(database)

      expect(database.query_value(<<~SQL)).to eq("O")
        SELECT tgenabled
        FROM pg_trigger
        WHERE tgrelid = 'public.catalog_price_versions'::regclass
          AND tgname = 'catalog_price_versions_history_protected'
      SQL

      database.migrate!(target: FINAL_POS_2C_MIGRATION_VERSION)

      migrated = database.execute(
        <<~SQL,
          SELECT created_by_actor_id::text, creation_request_fingerprint, creation_result::text
          FROM public.catalog_price_versions
          WHERE id = $1::uuid
        SQL
        [ fixture.fetch(:price_id) ]
      ).first
      expected_result = fixture.fetch(:original_result).merge(
        "created_by_actor_id" => fixture.fetch(:actor_id)
      )

      expect(migrated.fetch("created_by_actor_id")).to eq(fixture.fetch(:actor_id))
      expect(JSON.parse(migrated.fetch("creation_result"))).to eq(expected_result)
      expect(migrated.fetch("creation_request_fingerprint")).to eq(
        actor_bound_fingerprint(expected_result)
      )
      expect(database.migration_versions).to include(FINAL_POS_2C_MIGRATION_VERSION)
      expect(database.query_value(<<~SQL)).to eq("O")
        SELECT tgenabled
        FROM pg_trigger
        WHERE tgrelid = 'public.catalog_price_versions'::regclass
          AND tgname = 'catalog_price_versions_history_protected'
      SQL
    end
  end

  it "upgrades an edited retained Price without changing its original replay semantics" do
    DisposableMigrationDatabase.open do |database|
      database.migrate!(target: PRE_ACTOR_MIGRATION_VERSION)
      fixture = install_retained_price(database, edited: true)

      database.migrate!(target: FINAL_POS_2C_MIGRATION_VERSION)

      migrated = database.execute(
        <<~SQL,
          SELECT created_by_actor_id::text, amount_minor::text,
                 creation_request_fingerprint, creation_result::text
          FROM public.catalog_price_versions
          WHERE id = $1::uuid
        SQL
        [ fixture.fetch(:price_id) ]
      ).first
      expected_result = fixture.fetch(:original_result).merge(
        "created_by_actor_id" => fixture.fetch(:actor_id)
      )

      expect(migrated.fetch("created_by_actor_id")).to eq(fixture.fetch(:actor_id))
      expect(migrated.fetch("amount_minor")).to eq(fixture.fetch(:edited_amount_minor).to_s)
      expect(JSON.parse(migrated.fetch("creation_result"))).to eq(expected_result)
      expect(migrated.fetch("creation_request_fingerprint")).to eq(
        actor_bound_fingerprint(expected_result)
      )

      database.with_active_record_connection do
        replay = Catalog::Infrastructure::Persistence::ActiveRecordCatalogAdministration.new.create_price(
          scope: Catalog::Application::Contracts::CatalogScope.new(
            organization_id: fixture.fetch(:organization_id),
            brand_id: fixture.fetch(:brand_id),
            branch_id: fixture.fetch(:branch_id)
          ),
          actor_id: fixture.fetch(:actor_id),
          attributes: {
            variant_id: fixture.fetch(:variant_id),
            creation_request_id: fixture.fetch(:request_id),
            amount_minor: fixture.fetch(:original_amount_minor),
            effective_from: Time.iso8601(fixture.fetch(:original_effective_from)),
            effective_until: nil
          }
        )

        expect(replay.target_id).to eq(fixture.fetch(:price_id))
        expect(replay.record.transform_keys(&:to_s)).to eq(expected_result)
      end
    end
  end

  it "attributes multiple retained Prices to their own historical actors and results" do
    DisposableMigrationDatabase.open do |database|
      database.migrate!(target: PRE_ACTOR_MIGRATION_VERSION)
      first = install_retained_price(database, original_amount_minor: 32_000)
      second = install_retained_price(
        database,
        references: first.slice(:organization_id, :brand_id, :branch_id),
        catalog: first.slice(:category_id, :product_id, :variant_id),
        actor_id: SecureRandom.uuid,
        original_amount_minor: 64_000,
        original_effective_until: "2027-01-10T03:04:05.123456Z"
      )

      database.migrate!(target: FINAL_POS_2C_MIGRATION_VERSION)

      migrated = database.query_rows(<<~SQL).to_h { |row| [ row.fetch(0), row.drop(1) ] }
        SELECT id::text, created_by_actor_id::text, creation_result::text
        FROM public.catalog_price_versions
        ORDER BY id
      SQL

      [ first, second ].each do |fixture|
        actor_id, result_json = migrated.fetch(fixture.fetch(:price_id))
        expect(actor_id).to eq(fixture.fetch(:actor_id))
        expect(JSON.parse(result_json)).to eq(
          fixture.fetch(:original_result).merge("created_by_actor_id" => fixture.fetch(:actor_id))
        )
      end
      expect(first.fetch(:actor_id)).not_to eq(second.fetch(:actor_id))
      expect(database.query_value(<<~SQL)).to eq("true")
        SELECT indisunique::text
        FROM pg_index
        WHERE indexrelid = 'public.uq_catalog_price_versions_actor_creation_request'::regclass
      SQL
    end
  end

  it "rolls back the entire actor migration when one retained Price has conflicting creation actors" do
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
        stable_key: "catalog.price.create/#{fixture.fetch(:price_id)}/conflicting-evidence"
      )
      versions_before = database.migration_versions
      price_before = database.query_rows(
        "SELECT * FROM public.catalog_price_versions WHERE id = " \
          "'#{fixture.fetch(:price_id)}'::uuid"
      )

      result = database.migrate!(target: "20261204105000", allow_failure: true)

      expect(result).not_to be_success
      expect("#{result.stdout}\n#{result.stderr}").to include(
        "Price 1050 backfill has ambiguous creation events for Price #{fixture.fetch(:price_id)}"
      )
      expect(database.migration_versions).to eq(versions_before)
      expect(database.query_value(<<~SQL)).to eq("0")
        SELECT count(*)
        FROM information_schema.columns
        WHERE table_schema = 'public'
          AND table_name = 'catalog_price_versions'
          AND column_name = 'created_by_actor_id'
      SQL
      expect(database.query_rows(
        "SELECT * FROM public.catalog_price_versions WHERE id = " \
          "'#{fixture.fetch(:price_id)}'::uuid"
      )).to eq(price_before)
      expect(database.query_value(<<~SQL)).to eq("O")
        SELECT tgenabled
        FROM pg_trigger
        WHERE tgrelid = 'public.catalog_price_versions'::regclass
          AND tgname = 'catalog_price_versions_history_protected'
      SQL
    end
  end

  it "rolls back without guessing when a retained Price has no creation event" do
    DisposableMigrationDatabase.open do |database|
      database.migrate!(target: PRE_ACTOR_MIGRATION_VERSION)
      fixture = install_retained_price(database, append_audit: false)
      versions_before = database.migration_versions
      result_before = database.query_value(<<~SQL)
        SELECT creation_result::text
        FROM public.catalog_price_versions
        WHERE id = '#{fixture.fetch(:price_id)}'::uuid
      SQL

      result = database.migrate!(target: "20261204105000", allow_failure: true)

      expect(result).not_to be_success
      expect("#{result.stdout}\n#{result.stderr}").to include(
        "Price 1050 backfill missing exact creation event for Price #{fixture.fetch(:price_id)}"
      )
      expect(database.migration_versions).to eq(versions_before)
      expect(database.query_value(<<~SQL)).to eq("0")
        SELECT count(*)
        FROM information_schema.columns
        WHERE table_schema = 'public'
          AND table_name = 'catalog_price_versions'
          AND column_name = 'created_by_actor_id'
      SQL
      expect(database.query_value(<<~SQL)).to eq(result_before)
        SELECT creation_result::text
        FROM public.catalog_price_versions
        WHERE id = '#{fixture.fetch(:price_id)}'::uuid
      SQL
    end
  end

  it "rejects a retained Price whose historical creation result is noncanonical" do
    DisposableMigrationDatabase.open do |database|
      database.migrate!(target: "20261204100000")
      fixture = install_retained_price(database)
      database.execute(<<~SQL)
        UPDATE public.catalog_price_versions
        SET creation_result = jsonb_set(creation_result, '{amount_minor}', '31000'::jsonb),
            updated_at = now()
        WHERE id = '#{fixture.fetch(:price_id)}'::uuid
      SQL
      database.migrate!(target: PRE_ACTOR_MIGRATION_VERSION)
      versions_before = database.migration_versions
      invalid_result_before = database.query_value(<<~SQL)
        SELECT creation_result::text
        FROM public.catalog_price_versions
        WHERE id = '#{fixture.fetch(:price_id)}'::uuid
      SQL

      result = database.migrate!(target: "20261204105000", allow_failure: true)

      expect(result).not_to be_success
      expect("#{result.stdout}\n#{result.stderr}").to include(
        "Price 1050 backfill has invalid original creation result for Price #{fixture.fetch(:price_id)}"
      )
      expect(database.migration_versions).to eq(versions_before)
      expect(database.query_value(<<~SQL)).to eq(invalid_result_before)
        SELECT creation_result::text
        FROM public.catalog_price_versions
        WHERE id = '#{fixture.fetch(:price_id)}'::uuid
      SQL
      expect(database.query_value(<<~SQL)).to eq("0")
        SELECT count(*)
        FROM information_schema.columns
        WHERE table_schema = 'public'
          AND table_name = 'catalog_price_versions'
          AND column_name = 'created_by_actor_id'
      SQL
    end
  end

  it "preserves runtime immutability, authorized creation, actor-bound replay, and Audit enforcement" do
    DisposableMigrationDatabase.open do |database|
      database.migrate!(target: PRE_ACTOR_MIGRATION_VERSION)
      retained = install_retained_price(database)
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
          forbidden_replay_metadata_update_sql(retained:, authorization:)
        )
      end
      retained_result = database.query_value(<<~SQL)
        SELECT creation_result::text
        FROM public.catalog_price_versions
        WHERE id = '#{retained.fetch(:price_id)}'::uuid
      SQL
      expect(JSON.parse(retained_result)).to eq(
        retained.fetch(:original_result).merge("created_by_actor_id" => retained.fetch(:actor_id))
      )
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

  def install_retained_price(
    database, edited: false, actor_id: SecureRandom.uuid, references: nil, catalog: nil,
    original_amount_minor: 31_000, original_effective_until: nil, append_audit: true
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
    before_state = database.query_value(<<~SQL)
      SELECT jsonb_build_array(jsonb_build_object(
        'table_name', 'catalog_price_versions',
        'target_type', 'catalog.price_version',
        'target_id', '#{price_id}'::uuid,
        'state', NULL
      ))::text
    SQL
    after_state = database.query_value(<<~SQL)
      SELECT jsonb_build_array(jsonb_build_object(
        'table_name', 'catalog_price_versions',
        'target_type', 'catalog.price_version',
        'target_id', prices.id,
        'state', to_jsonb(prices) - ARRAY['created_at', 'updated_at']::text[]
      ))::text
      FROM public.catalog_price_versions AS prices
      WHERE prices.id = '#{price_id}'::uuid
    SQL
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
