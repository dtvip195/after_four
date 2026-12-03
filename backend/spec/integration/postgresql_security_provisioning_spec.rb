require "rails_helper"
require "json"
require "open3"
require_relative "../support/disposable_migration_database"

RSpec.describe "PostgreSQL security provisioning" do
  self.use_transactional_tests = false

  it "loads the Restore manifest dependency in the Rails-free one-shot runtime" do
    verifier_path = Rails.root.join(
      "app/contexts/platform/database_security/infrastructure/verifier.rb"
    )
    program = <<~RUBY
      require #{verifier_path.to_s.inspect}
      abort "Restore schema verifier is not loaded" unless defined?(
        Platform::RestoreControl::Infrastructure::PostgresqlSchema
      )
    RUBY

    _stdout, stderr, status = Open3.capture3(RbConfig.ruby, "-e", program)

    expect(status).to be_success, stderr
  end

  it "bootstraps a fresh database so migrations create objects as a non-login owner" do
    DisposableMigrationDatabase.open do |database|
      manifest = security_manifest(database)
      database.track_owned_roles!(*manifest.roles.values)

      database.with_sql_connection do |connection|
        provisioner(connection, manifest).bootstrap!
        expect(verifier(connection, manifest).bootstrap_call).to be_success
      end

      expect_sqlstate_as(
        database, manifest.fetch(:runtime),
        "CREATE TABLE public.runtime_forbidden (id uuid)", "42501"
      )
      database.execute_as(manifest.fetch(:migration_executor), <<~SQL)
        SET ROLE #{quoted(manifest.fetch(:application_owner))};
        CREATE TABLE public.bootstrap_owned (id uuid PRIMARY KEY);
      SQL
      expect(database.query_value(<<~SQL)).to eq(manifest.fetch(:application_owner))
        SELECT owners.rolname
        FROM pg_class AS tables
        JOIN pg_roles AS owners ON owners.oid = tables.relowner
        WHERE tables.oid = 'public.bootstrap_owned'::regclass
      SQL

      database.execute_as(manifest.fetch(:migration_executor), <<~SQL)
        SET ROLE #{quoted(manifest.fetch(:restore_owner))};
        CREATE SCHEMA bootstrap_restore_owned;
      SQL
      expect(database.query_value(<<~SQL)).to eq(manifest.fetch(:restore_owner))
        SELECT owners.rolname
        FROM pg_namespace AS schemas
        JOIN pg_roles AS owners ON owners.oid = schemas.nspowner
        WHERE schemas.nspname = 'bootstrap_restore_owned'
      SQL
    end
  end

  it "provisions exact role, ownership, ACL, reader and restore-controller guarantees" do
    DisposableMigrationDatabase.open do |database|
      database.migrate!
      Platform::RestoreControl::Infrastructure::PostgresqlLedger.new(
        connection_factory: -> { raise "not used" }
      )
      database.execute(Platform::RestoreControl::Infrastructure::PostgresqlSchema::SQL)
      install_restore_generation(database)
      ids = install_audit_fixture(database)
      catalog_ids = install_catalog_security_fixture(database, references: ids)
      runtime_authorization = install_catalog_runtime_authorization_fixture(database, references: ids)
      manifest = security_manifest(database)
      database.track_owned_roles!(*manifest.roles.values)

      database.with_sql_connection do |connection|
        provisioner(connection, manifest).apply!
        expect(verifier(connection, manifest).call).to be_success
      end
      password = SecureRandom.hex(32)
      identity_password = SecureRandom.hex(32)
      restore_password = SecureRandom.hex(32)
      database.execute(<<~SQL)
        ALTER ROLE #{quoted(manifest.fetch(:runtime))} PASSWORD '#{password}';
        ALTER ROLE #{quoted(manifest.fetch(:identity_authentication_executor))} PASSWORD '#{identity_password}';
        ALTER ROLE #{quoted(manifest.fetch(:restore_controller))} PASSWORD '#{restore_password}';
      SQL
      exercise_identity_authentication_executor(
        database,
        manifest.fetch(:identity_authentication_executor),
        identity_password,
        references: ids,
        authorization: runtime_authorization
      )
      with_runtime_login(database, manifest.fetch(:runtime), password) do |runtime|
        expect(runtime.exec("SELECT session_user, current_user").first.values).to eq(
          [ manifest.fetch(:runtime), manifest.fetch(:runtime) ]
        )
        appended = runtime.exec(append_sql(ids)).first
        expect(appended.fetch("disposition")).to eq("inserted_in_current_transaction")
        expect_sqlstate(runtime, "SELECT * FROM public.organization_audit_events", "42501")
        expect_sqlstate(runtime, "UPDATE public.organization_audit_events SET outcome = 'changed'", "42501")
        expect(runtime.exec("SELECT count(*) FROM public.role_assignments").getvalue(0, 0)).to eq("1")
        expect_sqlstate(
          runtime,
          "UPDATE public.authentication_sessions " \
            "SET secret_verifier_digest = repeat('0', 64) WHERE false",
          "42501"
        )
        expect_sqlstate(
          runtime,
          "UPDATE public.authentication_sessions SET revoked_at = NULL WHERE false",
          "42501"
        )
        expect_sqlstate(
          runtime,
          "UPDATE public.authentication_sessions " \
            "SET absolute_expires_at = absolute_expires_at + interval '1 hour' WHERE false",
          "42501"
        )
        expect_sqlstate(
          runtime,
          "UPDATE public.users SET status = 'active' WHERE false",
          "42501"
        )
        expect_sqlstate(runtime, "INSERT INTO public.role_assignments DEFAULT VALUES", "42501")
        expect_sqlstate(runtime, "INSERT INTO public.session_mfa_assurances DEFAULT VALUES", "42501")
        expect_sqlstate(
          runtime,
          "UPDATE public.session_mfa_assurances " \
            "SET expires_at = expires_at + interval '1 hour' WHERE false",
          "42501"
        )
        expect_sqlstate(
          runtime,
          "SELECT public.identity_issue_authentication_session(" \
            "'#{runtime_authorization.fetch(:actor_id)}'::uuid, '#{SecureRandom.uuid}'::uuid, " \
            "repeat('0', 64), repeat('1', 64), now())",
          "42501"
        )
        expect_sqlstate(runtime, "SET ROLE #{quoted(manifest.fetch(:application_owner))}", "42501")
        expect_sqlstate(runtime, "SET session_replication_role = replica", "42501")
        expect(runtime.exec("SELECT count(*) FROM public.products").getvalue(0, 0)).to eq("1")
        expect_sqlstate(
          runtime,
          "UPDATE public.products SET lifecycle_status = 'active' " \
            "WHERE id = '#{catalog_ids.fetch(:product_id)}'::uuid",
          "42501"
        )
        expect_catalog_open_rejected(
          runtime, references: ids, authorization: runtime_authorization,
          actor_id: SecureRandom.uuid
        )
        expect_catalog_open_rejected(
          runtime, references: ids, authorization: runtime_authorization,
          organization_id: ids.fetch(:other_organization_id)
        )
        exercise_authorized_runtime_category_create(
          runtime,
          references: ids,
          authorization: runtime_authorization
        )
        exercise_rejected_runtime_catalog_receipts(
          runtime,
          references: ids,
          authorization: runtime_authorization
        )
        expect_sqlstate(
          runtime,
          "UPDATE public.categories SET name = 'Unaudited category change' " \
            "WHERE id = '#{catalog_ids.fetch(:category_id)}'::uuid",
          "42501"
        )
        expect_sqlstate(
          runtime,
          <<~SQL,
            INSERT INTO public.catalog_price_versions (
              id, organization_id, brand_id, branch_id, variant_id, creation_request_id,
              amount_minor, currency_code, lifecycle_status, effective_from, submitted_at,
              published_at, publication_decision_reference, lock_version, created_at, updated_at
            ) VALUES (
              '#{SecureRandom.uuid}', '#{ids.fetch(:organization_id)}', '#{catalog_ids.fetch(:brand_id)}',
              '#{catalog_ids.fetch(:branch_id)}', '#{catalog_ids.fetch(:variant_id)}', '#{SecureRandom.uuid}',
              23000, 'VND', 'published', now(), now(), now(), '#{SecureRandom.uuid}', 0, now(), now()
            )
          SQL
          "42501"
        )
        expect_sqlstate(
          runtime,
          "UPDATE public.catalog_price_versions SET lifecycle_status = 'published', " \
            "published_at = now(), publication_decision_reference = '#{SecureRandom.uuid}'::uuid " \
            "WHERE id = '#{catalog_ids.fetch(:submitted_price_id)}'::uuid",
          "42501"
        )
        expect_sqlstate(
          runtime,
          "UPDATE public.catalog_price_versions SET lifecycle_status = 'cancelled', cancelled_at = now() " \
            "WHERE id = '#{catalog_ids.fetch(:published_price_id)}'::uuid",
          "42501"
        )
        %w[
          authentication_sessions catalog_branch_assortments catalog_branch_menus
          catalog_modifier_applications catalog_modifier_groups catalog_modifier_options
          catalog_price_versions categories employees orders outbox_events payment_attempts
          payment_review_cases payments preparation_dispatch_attempts preparation_dispatches
          product_variants products users
        ].each do |retained_table|
          expect_sqlstate(runtime, "DELETE FROM public.#{retained_table} WHERE false", "42501")
        end
      end
      exercise_catalog_authorization_locked_revocation_race(
        database,
        manifest.fetch(:runtime),
        password,
        references: ids,
        authorization: runtime_authorization.fetch(:locked_race)
      )
      exercise_catalog_authorization_invalidation_checks(
        database,
        manifest.fetch(:runtime),
        password,
        references: ids,
        authorization: runtime_authorization
      )
      exercise_catalog_authorization_revocation_race(
        database,
        manifest.fetch(:runtime),
        password,
        references: ids,
        authorization: runtime_authorization
      )

      reader_count = database.execute_as(
        manifest.fetch(:audit_reader), "SELECT count(*) FROM public.organization_audit_events"
      ).getvalue(0, 0)
      expect(reader_count).to eq("4")
      expect_sqlstate_as(
        database, manifest.fetch(:audit_reader),
        "DELETE FROM public.organization_audit_events", "42501"
      )

      restore_count = database.execute_as(
        manifest.fetch(:restore_reader), "SELECT count(*) FROM restore_control.generations"
      ).getvalue(0, 0)
      expect(restore_count).to eq("1")
      expect_sqlstate_as(
        database, manifest.fetch(:restore_controller),
        "INSERT INTO restore_control.generations " \
          "(target_identity, target_generation, fencing_token, state, producer_identity, " \
          "target_attestation, created_at) VALUES " \
          "('forged', gen_random_uuid(), 2, 'quarantined', 'attacker', '{}'::jsonb, now())",
        "42501"
      )
      controller_configuration = database.rails_configuration(
        username: manifest.fetch(:restore_controller), password: restore_password
      )
      controller_factory = lambda do
        PG.connect(
          host: controller_configuration.fetch(:host), port: controller_configuration.fetch(:port),
          dbname: controller_configuration.fetch(:database),
          user: controller_configuration.fetch(:username), password: controller_configuration.fetch(:password)
        )
      end
      controller_ledger = Platform::RestoreControl::Infrastructure::PostgresqlLedger.new(
        connection_factory: controller_factory
      )
      controller_generation = SecureRandom.uuid
      controller_attestation = Platform::RestoreControl::Domain::TargetGenerationAttestation.new(
        target_identity: "controller-function-test",
        target_generation: controller_generation,
        environment_identity: "local.security-proof",
        database_system_identity: "postgres.security-proof",
        storage_identity: "database.controller-function-test",
        postgresql_version: "18.7",
        observer_identity: "database.security.spec"
      )
      controller_token = controller_ledger.create_generation(
        target_identity: "controller-function-test",
        target_generation: controller_generation,
        producer_identity: "security.provisioning",
        target_attestation: controller_attestation,
        created_at: Time.utc(2026, 12, 2)
      )
      expect(controller_token).to eq(1)
      exercise_controller_restore_lifecycle(
        ledger: controller_ledger,
        target_generation: controller_generation,
        target_attestation: controller_attestation,
        fencing_token: controller_token
      )
      expect_sqlstate_as(
        database, manifest.fetch(:restore_reader),
        "INSERT INTO restore_control.targets VALUES ('forbidden', gen_random_uuid(), 1, 'quarantined', now())",
        "42501"
      )
      expect_sqlstate_as(
        database, manifest.fetch(:restore_controller),
        "TRUNCATE restore_control.evidence", "42501"
      )

      migration_identity = database.execute_as(
        manifest.fetch(:migration_executor),
        "SET ROLE #{quoted(manifest.fetch(:application_owner))}; SELECT current_user"
      ).getvalue(0, 0)
      expect(migration_identity).to eq(manifest.fetch(:application_owner))

      outsider = "afb_outsider_#{SecureRandom.hex(4)}"
      database.track_owned_roles!(outsider)
      database.execute("CREATE ROLE #{quoted(outsider)} NOLOGIN NOINHERIT")
      expect_sqlstate_as(database, outsider, append_sql(ids.merge(event_id: SecureRandom.uuid)), "42501")

      database.execute(<<~SQL)
        GRANT UPDATE ON public.organization_audit_events TO #{quoted(manifest.fetch(:runtime))};
        GRANT USAGE ON SCHEMA public TO #{quoted(outsider)};
        GRANT SELECT ON public.organization_audit_events TO #{quoted(outsider)};
        GRANT #{quoted(manifest.fetch(:application_owner))} TO #{quoted(manifest.fetch(:runtime))}
          WITH INHERIT TRUE, SET TRUE, ADMIN FALSE;
        GRANT #{quoted(manifest.fetch(:audit_owner))} TO #{quoted(outsider)}
          WITH INHERIT FALSE, SET TRUE, ADMIN FALSE;
        ALTER DEFAULT PRIVILEGES FOR ROLE #{quoted(manifest.fetch(:audit_owner))}
          GRANT SELECT ON TABLES TO #{quoted(outsider)};
        ALTER ROLE #{quoted(manifest.fetch(:runtime))} IN DATABASE #{quoted(database.name)}
          SET statement_timeout = '1ms';
        GRANT UPDATE(state) ON restore_control.attempts
          TO #{quoted(manifest.fetch(:restore_controller))};
      SQL
      expect(
        database.execute_as(
          manifest.fetch(:restore_controller),
          "UPDATE restore_control.attempts SET state = state WHERE false"
        ).cmd_tuples
      ).to eq(0)
      database.with_sql_connection do |connection|
        drift = verifier(connection, manifest).call
        expect(drift).not_to be_success
        expect(drift.violations.join("\n")).to include("organization_audit_events privileges differ")
        expect(drift.violations.join("\n")).to include("unexpected grantee #{outsider}")
        expect(drift.violations.join("\n")).to include("default ACL exposes")
        expect(drift.violations.join("\n")).to include("memberships differ")
        expect(drift.violations.join("\n")).to include("#{outsider} has unexpected membership")
        expect(drift.violations.join("\n")).to include("has database role settings")
        expect(drift.violations.join("\n")).to include(
          "column restore_control.attempts.state exposes UPDATE to #{manifest.fetch(:restore_controller)}"
        )

        provisioner(connection, manifest).apply!
        expect(verifier(connection, manifest).call).to be_success
      end
      expect_sqlstate_as(
        database, manifest.fetch(:restore_controller),
        "UPDATE restore_control.attempts SET state = state WHERE false", "42501"
      )
      expect_sqlstate_as(database, outsider, "SET ROLE #{quoted(manifest.fetch(:audit_owner))}", "42501")
      expect_sqlstate_as(database, outsider, "SELECT * FROM public.organization_audit_events", "42501")

      database.execute_as(manifest.fetch(:audit_owner), <<~SQL)
        BEGIN;
        ALTER TABLE public.organization_audit_events DISABLE TRIGGER organization_audit_events_reject_update_delete;
        UPDATE public.organization_audit_events SET outcome = 'owner_bypass';
        ROLLBACK;
      SQL
      expect(database.query_value("SELECT outcome FROM public.organization_audit_events")).to eq("recorded")

      database.execute("CREATE VIEW public.unreviewed_security_view AS SELECT 1 AS value")
      database.with_sql_connection do |connection|
        expect(verifier(connection, manifest).call.violations).to include(
          "relation public.unreviewed_security_view is unclassified"
        )
        expect { provisioner(connection, manifest).apply! }.to raise_error(
          Platform::DatabaseSecurity::Infrastructure::Provisioner::PrerequisiteMissing,
          /does not classify relation kinds: unreviewed_security_view/
        )
      end
      database.execute("DROP VIEW public.unreviewed_security_view")
    end
  end

  it "executes a real Catalog Rails request and production composition as the provisioned runtime role" do
    DisposableMigrationDatabase.open do |database|
      database.migrate!
      Platform::RestoreControl::Infrastructure::PostgresqlLedger.new(
        connection_factory: -> { raise "not used" }
      )
      database.execute(Platform::RestoreControl::Infrastructure::PostgresqlSchema::SQL)
      references = install_audit_fixture(database)
      catalog = install_catalog_security_fixture(database, references:)
      authorization = install_catalog_runtime_authorization_fixture(database, references:)
      manifest = security_manifest(database)
      database.track_owned_roles!(*manifest.roles.values)
      database.with_sql_connection do |connection|
        provisioner(connection, manifest).apply!
      end

      runtime_password = SecureRandom.hex(32)
      identity_password = SecureRandom.hex(32)
      database.execute(<<~SQL)
        ALTER ROLE #{quoted(manifest.fetch(:runtime))} PASSWORD '#{runtime_password}';
        ALTER ROLE #{quoted(manifest.fetch(:identity_authentication_executor))}
          PASSWORD '#{identity_password}';
      SQL

      original_configuration = ActiveRecord::Base.connection_db_config.configuration_hash
      identity_connection = Identity::Infrastructure::Persistence::AuthenticationAuthorityConnection
      identity_original_configuration = identity_connection.connection_db_config.configuration_hash
      identity_connection.establish_connection(
        database.rails_configuration(
          username: manifest.fetch(:identity_authentication_executor),
          password: identity_password
        )
      )
      authority = Identity::Infrastructure::Adapters::PostgresqlAuthenticationAuthority.new(
        connection_class: identity_connection
      )
      allow(IdentityComposition).to receive(:dependencies).and_return(
        IdentityComposition::Dependencies.new(
          credential_authenticator: Identity::Infrastructure::Adapters::DeviseCredentialAuthenticator.new(
            authority:
          ),
          session_store: Identity::Infrastructure::Adapters::ActiveRecordSessionStore.new(authority:)
        )
      )
      ActiveRecord::Base.establish_connection(
        database.rails_configuration(
          username: manifest.fetch(:runtime),
          password: runtime_password
        )
      )

      request = ActionDispatch::Integration::Session.new(Rails.application)
      request.post(
        "/api/v1/brands/#{references.fetch(:brand_id)}/catalog/categories",
        params: { data: { code: "RUNTIME-REQUEST", name: "Runtime Request" } },
        headers: {
          "Cookie" => "after_four_session=#{authorization.fetch(:session_id)}." \
            "#{authorization.fetch(:session_secret)}",
          "Origin" => "http://localhost:5173",
          "X-CSRF-Token" => "csrf"
        },
        as: :json
      )

      expect(request.response).to have_http_status(:created)
      category_body = request.response.parsed_body
      category_id = category_body.dig("data", "id")
      event_id = category_body.dig("meta", "audit_event_id")

      price_request_id = SecureRandom.uuid
      price_path = "/api/v1/brands/#{references.fetch(:brand_id)}/branches/" \
        "#{references.fetch(:branch_id)}/catalog/price-versions"
      price_headers = {
        "Cookie" => "after_four_session=#{authorization.fetch(:session_id)}." \
          "#{authorization.fetch(:session_secret)}",
        "Origin" => "http://localhost:5173",
        "X-CSRF-Token" => "csrf",
        "Idempotency-Key" => price_request_id
      }
      price_params = {
        data: {
          variant_id: catalog.fetch(:variant_id),
          amount_minor: "33000",
          effective_from: "2030-01-01T00:00:00Z"
        }
      }
      request.post(price_path, params: price_params, headers: price_headers, as: :json)
      expect(request.response).to have_http_status(:created)
      expect(request.response.headers.fetch("Idempotent-Replayed")).to eq("false")
      price_body = request.response.parsed_body
      request.post(price_path, params: price_params, headers: price_headers, as: :json)
      expect(request.response).to have_http_status(:created)
      expect(request.response.headers.fetch("Idempotent-Replayed")).to eq("true")
      expect(request.response.parsed_body.dig("data", "id")).to eq(price_body.dig("data", "id"))
      expect(request.response.parsed_body.dig("meta", "audit_event_id"))
        .to eq(price_body.dig("meta", "audit_event_id"))

      ActiveRecord::Base.establish_connection(original_configuration)
      expect(database.query_value(
        "SELECT code FROM public.categories WHERE id = '#{category_id}'::uuid"
      )).to eq("RUNTIME-REQUEST")
      expect(database.query_value(<<~SQL)).to eq("category_create")
        SELECT metadata->>'operation'
        FROM public.organization_audit_events
        WHERE id = '#{event_id}'::uuid
      SQL
      expect(database.query_value(<<~SQL)).to eq("1")
        SELECT count(*)
        FROM public.catalog_price_versions
        WHERE organization_id = '#{references.fetch(:organization_id)}'::uuid
          AND creation_request_id = '#{price_request_id}'
      SQL
    ensure
      identity_connection&.connection_pool&.disconnect!
      identity_connection&.establish_connection(identity_original_configuration) if identity_original_configuration
      ActiveRecord::Base.establish_connection(original_configuration) if original_configuration
    end
  end

  it "rolls back roles and ownership when provisioning fails after ownership transfer" do
    DisposableMigrationDatabase.open do |database|
      database.migrate!
      database.execute(Platform::RestoreControl::Infrastructure::PostgresqlSchema::SQL)
      manifest = security_manifest(database)
      database.track_owned_roles!(*manifest.roles.values)
      original_owner = database.query_value(<<~SQL)
        SELECT owners.rolname
        FROM pg_class AS tables
        JOIN pg_roles AS owners ON owners.oid = tables.relowner
        WHERE tables.oid = 'public.organizations'::regclass
      SQL

      database.with_sql_connection do |connection|
        expect do
          provisioner(connection, manifest).apply!(
            failure_injector: ->(stage) { raise "injected provisioning failure" if stage == :after_ownership }
          )
        end.to raise_error("injected provisioning failure")
      end

      expect(database.query_value("SELECT count(*) FROM pg_roles WHERE rolname = '#{manifest.fetch(:runtime)}'")).to eq("0")
      expect(database.query_value(<<~SQL)).to eq(original_owner)
        SELECT owners.rolname
        FROM pg_class AS tables
        JOIN pg_roles AS owners ON owners.oid = tables.relowner
        WHERE tables.oid = 'public.organizations'::regclass
      SQL
      database.with_sql_connection do |connection|
        result = verifier(connection, manifest).call
        expect(result).not_to be_success
        expect(result.violations).to include("missing role #{manifest.fetch(:runtime)}")
      end
    end
  end

  it "detects Restore operation security-mode and search-path drift" do
    DisposableMigrationDatabase.open do |database|
      database.migrate!
      database.execute(Platform::RestoreControl::Infrastructure::PostgresqlSchema::SQL)
      manifest = security_manifest(database)
      database.track_owned_roles!(*manifest.roles.values)

      database.with_sql_connection do |connection|
        provisioner(connection, manifest).apply!
      end
      database.execute(<<~SQL)
        ALTER FUNCTION restore_control.create_generation(varchar, uuid, varchar, jsonb, timestamptz)
          SECURITY INVOKER;
        ALTER FUNCTION restore_control.create_generation(varchar, uuid, varchar, jsonb, timestamptz)
          RESET ALL;
      SQL

      database.with_sql_connection do |connection|
        violations = verifier(connection, manifest).call.violations.join("\n")
        expect(violations).to include("restore_control.create_generation is not SECURITY DEFINER")
        expect(violations).to include("restore_control.create_generation search_path differs")
      end
    end
  end

  it "detects Restore trigger-manifest drift after provisioning" do
    DisposableMigrationDatabase.open do |database|
      database.migrate!
      database.execute(Platform::RestoreControl::Infrastructure::PostgresqlSchema::SQL)
      manifest = security_manifest(database)
      database.track_owned_roles!(*manifest.roles.values)

      database.with_sql_connection do |connection|
        provisioner(connection, manifest).apply!
      end
      database.execute("DROP TRIGGER restore_control_attempt_transition ON restore_control.attempts")

      database.with_sql_connection do |connection|
        expect(verifier(connection, manifest).call.violations.join("\n"))
          .to include("restore_control trigger manifest differs")
      end
    end
  end

  def security_manifest(database)
    suffix = database.name.split("_").last.first(8)
    Platform::DatabaseSecurity::Infrastructure::RoleManifest.new(prefix: "afb_#{suffix}")
  end

  def provisioner(connection, manifest)
    Platform::DatabaseSecurity::Infrastructure::Provisioner.new(connection:, manifest:)
  end

  def verifier(connection, manifest)
    Platform::DatabaseSecurity::Infrastructure::Verifier.new(connection:, manifest:)
  end

  def install_audit_fixture(database)
    references = database.insert_reference_fixture
    organization_id = references.fetch(:organization_id)
    other_organization_id = SecureRandom.uuid
    registration_id = SecureRandom.uuid
    database.execute(<<~SQL)
      INSERT INTO public.organizations (id, name, lock_version, created_at, updated_at)
      VALUES ('#{other_organization_id}', 'Other Security Organization', 0, now(), now());
      INSERT INTO public.organization_audit_event_catalog (
        registration_id, producer_key, event_type, event_version, actor_type,
        session_reference_mode, target_reference_mode, correlation_mode, causation_mode,
        idempotency_mode, system_invocation_mode, allowed_outcomes, metadata_max_bytes,
        failure_class, owner_decision_reference, owner_decision_date
      ) VALUES (
        '#{registration_id}', 'security.provisioning', 'security.provisioned', 1, 'human',
        'optional', 'forbidden', 'optional', 'optional', 'required', 'forbidden', ARRAY['recorded'],
        1024, 'atomic_fail_closed', 'delegated-security-program', DATE '2026-12-01'
      )
    SQL
    references.merge(
      organization_id:, other_organization_id:, registration_id:, actor_id: SecureRandom.uuid,
      event_id: SecureRandom.uuid
    )
  end

  def install_catalog_security_fixture(database, references:)
    organization_id = references.fetch(:organization_id)
    category_id = SecureRandom.uuid
    product_id = SecureRandom.uuid
    variant_id = SecureRandom.uuid
    submitted_price_id = SecureRandom.uuid
    published_price_id = SecureRandom.uuid
    publication_reference = SecureRandom.uuid
    database.execute(<<~SQL)
      INSERT INTO public.categories (
        id, brand_id, code, name, position, lifecycle_status, lock_version, created_at, updated_at
      ) VALUES (
        '#{category_id}', '#{references.fetch(:brand_id)}', 'SECURITY', 'Security', 0,
        'draft', 0, now(), now()
      );
      INSERT INTO public.products (
        id, brand_id, category_id, code, name, lifecycle_status, lock_version, created_at, updated_at
      ) VALUES (
        '#{product_id}', '#{references.fetch(:brand_id)}', '#{category_id}', 'SECURITY_PRODUCT',
        'Security Product', 'draft', 0, now(), now()
      );
      UPDATE public.categories
      SET lifecycle_status = 'active', updated_at = now()
      WHERE id = '#{category_id}';
      INSERT INTO public.product_variants (
        id, brand_id, product_id, code, name, position, lifecycle_status, is_default,
        customer_visible, lock_version, created_at, updated_at
      ) VALUES (
        '#{variant_id}', '#{references.fetch(:brand_id)}', '#{product_id}', 'SECURITY_VARIANT',
        'Security Variant', 0, 'draft', false, false, 0, now(), now()
      );
      INSERT INTO public.catalog_price_versions (
        id, organization_id, brand_id, branch_id, variant_id, creation_request_id,
        amount_minor, currency_code, lifecycle_status, effective_from, submitted_at,
        creation_request_fingerprint, creation_result, lock_version, created_at, updated_at
      ) VALUES (
        '#{submitted_price_id}', '#{organization_id}', '#{references.fetch(:brand_id)}',
        '#{references.fetch(:branch_id)}', '#{variant_id}', '#{SecureRandom.uuid}', 23000,
        'VND', 'submitted', now(), now(), '#{"a" * 64}', '{}'::jsonb, 0, now(), now()
      );
      INSERT INTO public.catalog_price_versions (
        id, organization_id, brand_id, branch_id, variant_id, creation_request_id,
        amount_minor, currency_code, lifecycle_status, effective_from, submitted_at,
        published_at, publication_decision_reference, creation_request_fingerprint,
        creation_result, lock_version, created_at, updated_at
      ) VALUES (
        '#{published_price_id}', '#{organization_id}', '#{references.fetch(:brand_id)}',
        '#{references.fetch(:branch_id)}', '#{variant_id}', '#{SecureRandom.uuid}', 24000,
        'VND', 'published', now() + interval '1 day', now(), now(), '#{publication_reference}',
        '#{"b" * 64}', '{}'::jsonb, 0, now(), now()
      );
    SQL
    references.merge(
      category_id:,
      product_id:,
      variant_id:,
      submitted_price_id:,
      published_price_id:
    )
  end

  def install_catalog_runtime_authorization_fixture(database, references:)
    actor_id = SecureRandom.uuid
    approver_id = SecureRandom.uuid
    session_id = SecureRandom.uuid
    role_assignment_id = SecureRandom.uuid
    assurance_id = SecureRandom.uuid
    price_assurance_id = SecureRandom.uuid
    locked_race_session_id = SecureRandom.uuid
    locked_race_assurance_id = SecureRandom.uuid
    session_secret = SecureRandom.urlsafe_base64(32, padding: false)
    locked_race_session_secret = SecureRandom.urlsafe_base64(32, padding: false)
    now = Time.now.utc
    database.execute(<<~SQL)
      INSERT INTO public.users (
        id, organization_id, username, status, encrypted_password, failed_attempts,
        lock_version, created_at, updated_at
      ) VALUES
        ('#{approver_id}', '#{references.fetch(:organization_id)}', 'security-approver', 'active',
          'not-used', 0, 0, now(), now()),
        ('#{actor_id}', '#{references.fetch(:organization_id)}', 'security-owner', 'active',
          'not-used', 0, 0, now(), now());
      INSERT INTO public.authentication_sessions (
        id, user_id, secret_verifier_digest, csrf_verifier_digest, authenticated_at,
        last_seen_at, idle_expires_at, absolute_expires_at, lock_version, created_at, updated_at
      ) VALUES
      (
        '#{session_id}', '#{actor_id}', '#{Digest::SHA256.hexdigest(session_secret)}',
        '#{Digest::SHA256.hexdigest('csrf')}', now(), now(), now() + interval '30 minutes',
        now() + interval '12 hours', 0, now(), now()
      ),
      (
        '#{locked_race_session_id}', '#{actor_id}',
        '#{Digest::SHA256.hexdigest(locked_race_session_secret)}',
        '#{Digest::SHA256.hexdigest('locked-race-csrf')}', now(), now(),
        now() + interval '30 minutes', now() + interval '12 hours', 0, now(), now()
      );
      INSERT INTO public.role_assignments (
        id, user_id, organization_id, role_code, effective_from, owner_approval_reference,
        approved_by_user_id, lock_version, created_at, updated_at
      ) VALUES (
        '#{role_assignment_id}', '#{actor_id}', '#{references.fetch(:organization_id)}',
        'owner', now() - interval '1 hour', '#{SecureRandom.uuid}', '#{approver_id}', 0, now(), now()
      );
      INSERT INTO public.session_mfa_assurances (
        id, session_id, user_id, organization_id, action_code, factor_class,
        verified_at, expires_at, created_at, updated_at
      ) VALUES
      (
        '#{assurance_id}', '#{session_id}', '#{actor_id}', '#{references.fetch(:organization_id)}',
        'catalog.category.manage', 'test', now() - interval '1 minute', now() + interval '10 minutes',
        now(), now()
      ),
      (
        '#{price_assurance_id}', '#{session_id}', '#{actor_id}', '#{references.fetch(:organization_id)}',
        'catalog.price.manage', 'test', now() - interval '1 minute', now() + interval '10 minutes',
        now(), now()
      ),
      (
        '#{locked_race_assurance_id}', '#{locked_race_session_id}', '#{actor_id}',
        '#{references.fetch(:organization_id)}', 'catalog.category.manage', 'test',
        now() - interval '1 minute', now() + interval '10 minutes', now(), now()
      );
    SQL
    {
      actor_id:,
      approver_id:,
      session_id:,
      role_assignment_id:,
      assurance_id:,
      session_secret:,
      correlation_id: SecureRandom.uuid,
      locked_race: {
        actor_id:,
        session_id: locked_race_session_id,
        role_assignment_id:,
        assurance_id: locked_race_assurance_id,
        session_secret: locked_race_session_secret,
        correlation_id: SecureRandom.uuid
      }
    }
  end

  def expect_catalog_open_rejected(
    runtime, references:, authorization:, actor_id: authorization.fetch(:actor_id),
    organization_id: references.fetch(:organization_id)
  )
    runtime.exec("BEGIN")
    expect_sqlstate(
      runtime,
      runtime.escape_literal(authorization.fetch(:session_secret)).then do |secret|
        <<~SQL
          SELECT public.catalog_open_runtime_mutation(
            'category_create', #{secret}::varchar, '#{organization_id}'::uuid,
            '#{references.fetch(:brand_id)}'::uuid, NULL::uuid, '#{actor_id}'::uuid,
            '#{authorization.fetch(:session_id)}'::uuid,
            '#{authorization.fetch(:correlation_id)}'::uuid,
            '#{authorization.fetch(:assurance_id)}'::uuid,
            '#{authorization.fetch(:role_assignment_id)}'::uuid, NULL::uuid
          )
        SQL
      end,
      "42501"
    )
  ensure
    runtime.exec("ROLLBACK") if runtime.transaction_status != PG::PQTRANS_IDLE
  end

  def exercise_authorized_runtime_category_create(runtime, references:, authorization:)
    category_id = SecureRandom.uuid
    runtime.exec("BEGIN")
    context = open_catalog_category_mutation(runtime, references:, authorization:)
    runtime.exec_params(
      "SELECT public.catalog_lock_runtime_authorization($1::uuid)",
      [ context ]
    )
    complete_runtime_category_create(
      runtime, context:, category_id:, references:, authorization:,
      code: "AUTHORIZED_RUNTIME", name: "Authorized Runtime"
    )
    runtime.exec("COMMIT")
    expect(runtime.exec_params(
      "SELECT name FROM public.categories WHERE id = $1::uuid",
      [ category_id ]
    ).first.fetch("name")).to eq("Authorized Runtime")
  ensure
    runtime.exec("ROLLBACK") if runtime.transaction_status != PG::PQTRANS_IDLE
  end

  def complete_runtime_category_create(
    runtime, context:, category_id:, references:, authorization:, code:, name:
  )
    runtime.exec(<<~SQL)
      INSERT INTO public.categories (
        id, brand_id, code, name, position, lifecycle_status, lock_version, created_at, updated_at
      ) VALUES (
        '#{category_id}', '#{references.fetch(:brand_id)}', '#{code}',
        '#{name}', 0, 'draft', 0, now(), now()
      )
    SQL
    evidence = runtime.exec_params(
      "SELECT * FROM public.catalog_runtime_mutation_evidence($1::uuid)",
      [ context ]
    ).first
    metadata = PG::Connection.escape_string(JSON.generate(
      "operation" => "category_create",
      "brand_reference" => references.fetch(:brand_id),
      "branch_reference" => "none",
      "capability" => "catalog.category.manage",
      "assurance_reference" => authorization.fetch(:assurance_id),
      "role_assignment_reference" => authorization.fetch(:role_assignment_id),
      "mutation_attempt_id" => context,
      "before_state" => evidence.fetch("before_state"),
      "before_state_digest" => evidence.fetch("before_state_digest"),
      "after_state" => evidence.fetch("after_state"),
      "after_state_digest" => evidence.fetch("after_state_digest"),
      "reason" => "none"
    ))
    runtime.exec(<<~SQL)
      SELECT * FROM public.audit_evidence_append_organization_event(
        '#{context}'::uuid, '#{references.fetch(:organization_id)}'::uuid,
        'b4000000-0000-4000-8000-000000000101'::uuid, 'security_critical'::varchar,
        'catalog.commercial_administration'::varchar, '#{evidence.fetch("stable_attempt_key")}'::varchar,
        'catalog.category.changed'::varchar, 2::smallint, now(),
        '#{authorization.fetch(:actor_id)}'::uuid, '#{authorization.fetch(:session_id)}'::uuid,
        '#{authorization.fetch(:correlation_id)}'::uuid, NULL::uuid,
        'catalog.category'::varchar, '#{category_id}'::uuid, 'succeeded'::varchar,
        '#{metadata}'::jsonb
      )
    SQL
    runtime.exec_params(
      "SELECT public.catalog_complete_runtime_mutation($1::uuid, $2::uuid)",
      [ context, context ]
    )
  end

  def exercise_identity_authentication_executor(database, username, password, references:, authorization:)
    with_runtime_login(database, username, password) do |executor|
      expect_sqlstate(executor, "SELECT * FROM public.users", "42501")
      expect_sqlstate(executor, "SELECT * FROM public.authentication_sessions", "42501")
      expect_sqlstate(
        executor,
        "SELECT public.catalog_open_runtime_mutation(" \
          "'category_create', 'secret', '#{references.fetch(:organization_id)}'::uuid, " \
          "'#{references.fetch(:brand_id)}'::uuid, NULL, '#{authorization.fetch(:actor_id)}'::uuid, " \
          "'#{authorization.fetch(:session_id)}'::uuid, '#{SecureRandom.uuid}'::uuid, " \
          "'#{authorization.fetch(:assurance_id)}'::uuid, " \
          "'#{authorization.fetch(:role_assignment_id)}'::uuid, NULL)",
        "42501"
      )

      session_id = SecureRandom.uuid
      session_secret = SecureRandom.urlsafe_base64(32, padding: false)
      secret_digest = Digest::SHA256.hexdigest(session_secret)
      csrf_digest = Digest::SHA256.hexdigest("executor-csrf")
      issued = executor.exec_params(
        "SELECT * FROM public.identity_issue_authentication_session(" \
          "$1::uuid, $2::uuid, $3::varchar, $4::varchar, now())",
        [ authorization.fetch(:actor_id), session_id, secret_digest, csrf_digest ]
      ).first
      expect(issued.fetch("session_id")).to eq(session_id)
      authenticated = executor.exec_params(
        "SELECT * FROM public.identity_authenticate_session(" \
          "$1::uuid, $2::varchar, now(), interval '5 minutes')",
        [ session_id, secret_digest ]
      ).first
      expect(authenticated.fetch("user_id")).to eq(authorization.fetch(:actor_id))
      expect(executor.exec_params(
        "SELECT public.identity_verify_session_csrf(" \
          "$1::uuid, $2::uuid, $3::varchar, now(), interval '5 minutes') AS verified",
        [ session_id, authorization.fetch(:actor_id), csrf_digest ]
      ).first.fetch("verified")).to eq("t")
      expect(executor.exec_params(
        "SELECT public.identity_revoke_authentication_session(" \
          "$1::uuid, $2::varchar, now(), 'security proof') AS revoked",
        [ session_id, secret_digest ]
      ).first.fetch("revoked")).to eq("t")
      expect(executor.exec_params(
        "SELECT * FROM public.identity_authenticate_session(" \
          "$1::uuid, $2::varchar, now(), interval '5 minutes')",
        [ session_id, secret_digest ]
      ).ntuples).to eq(0)
    end
  end

  def exercise_catalog_authorization_revocation_race(
    database, username, password, references:, authorization:
  )
    with_runtime_login(database, username, password) do |runtime|
      runtime.exec("BEGIN")
      context = open_catalog_category_mutation(runtime, references:, authorization:)
      database.execute(
        "UPDATE public.authentication_sessions " \
          "SET revoked_at = now(), revocation_reason = 'security race proof' " \
          "WHERE id = $1::uuid",
        [ authorization.fetch(:session_id) ]
      )
      expect_sqlstate(
        runtime,
        "SELECT public.catalog_lock_runtime_authorization('#{context}'::uuid)",
        "42501"
      )
    ensure
      runtime.exec("ROLLBACK") if runtime.transaction_status != PG::PQTRANS_IDLE
    end
  end

  def exercise_catalog_authorization_locked_revocation_race(
    database, username, password, references:, authorization:
  )
    category_id = SecureRandom.uuid
    marker = "locked-authorization-race-#{SecureRandom.hex(6)}"
    revocation = nil
    with_runtime_login(database, username, password) do |runtime|
      runtime.exec("BEGIN")
      context = open_catalog_category_mutation(runtime, references:, authorization:)
      runtime.exec_params("SELECT public.catalog_lock_runtime_authorization($1::uuid)", [ context ])
      revocation = Thread.new do
        database.execute(
          "UPDATE public.authentication_sessions SET revoked_at = now(), " \
            "revocation_reason = '#{marker}' " \
            "WHERE id = '#{authorization.fetch(:session_id)}'::uuid"
        )
      end
      wait_for_revocation_lock(database, marker:)
      complete_runtime_category_create(
        runtime, context:, category_id:, references:, authorization:,
        code: "LOCKED#{category_id.delete('-').first(12).upcase}",
        name: "Locked Authorization Race"
      )
      runtime.exec("COMMIT")
      revocation.value
    ensure
      runtime.exec("ROLLBACK") if runtime.transaction_status != PG::PQTRANS_IDLE
    end
    expect(database.query_value(<<~SQL)).to eq("Locked Authorization Race")
      SELECT name FROM public.categories WHERE id = '#{category_id}'::uuid
    SQL
    expect(database.query_value(<<~SQL)).to eq(marker)
      SELECT revocation_reason
      FROM public.authentication_sessions
      WHERE id = '#{authorization.fetch(:session_id)}'::uuid
    SQL
  ensure
    revocation&.join(5)
    raise "revocation worker did not finish" if revocation&.alive?
  end

  def wait_for_revocation_lock(database, marker:)
    deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + 5
    loop do
      waiting = database.query_value(<<~SQL)
        SELECT count(*)
        FROM pg_stat_activity
        WHERE datname = current_database()
          AND query LIKE '%#{marker}%'
          AND wait_event_type = 'Lock'
      SQL
      return if waiting.to_i.positive?
      raise "revocation did not wait on the authorization lock" if
        Process.clock_gettime(Process::CLOCK_MONOTONIC) >= deadline

      sleep 0.01
    end
  end

  def exercise_catalog_authorization_invalidation_checks(
    database, username, password, references:, authorization:
  )
    checks = [
      [
        "expired Session",
        "UPDATE public.authentication_sessions SET idle_expires_at = now() - interval '1 second' " \
          "WHERE id = '#{authorization.fetch(:session_id)}'::uuid",
        "UPDATE public.authentication_sessions SET idle_expires_at = now() + interval '30 minutes' " \
          "WHERE id = '#{authorization.fetch(:session_id)}'::uuid"
      ],
      [
        "suspended User",
        "UPDATE public.users SET status = 'suspended' " \
          "WHERE id = '#{authorization.fetch(:actor_id)}'::uuid",
        "UPDATE public.users SET status = 'active' " \
          "WHERE id = '#{authorization.fetch(:actor_id)}'::uuid; " \
          "UPDATE public.authentication_sessions SET revoked_at = NULL, revocation_reason = NULL " \
          "WHERE id = '#{authorization.fetch(:session_id)}'::uuid; " \
          "ALTER TABLE public.session_mfa_assurances " \
          "DISABLE TRIGGER session_mfa_assurances_protect_history; " \
          "UPDATE public.session_mfa_assurances SET invalidated_at = NULL, " \
          "invalidation_reference = NULL, updated_at = now() " \
          "WHERE id = '#{authorization.fetch(:assurance_id)}'::uuid; " \
          "ALTER TABLE public.session_mfa_assurances " \
          "ENABLE TRIGGER session_mfa_assurances_protect_history"
      ],
      [
        "terminated Role Assignment",
        "UPDATE public.role_assignments SET terminated_at = now(), " \
          "termination_approval_reference = '#{SecureRandom.uuid}'::uuid, " \
          "terminated_by_user_id = '#{authorization.fetch(:approver_id)}'::uuid, " \
          "lock_version = lock_version + 1, updated_at = now() + interval '1 microsecond' " \
          "WHERE id = '#{authorization.fetch(:role_assignment_id)}'::uuid",
        "ALTER TABLE public.role_assignments DISABLE TRIGGER role_assignments_protect_history; " \
          "UPDATE public.role_assignments SET terminated_at = NULL, " \
          "termination_approval_reference = NULL, terminated_by_user_id = NULL, " \
          "lock_version = lock_version - 1, updated_at = now() " \
          "WHERE id = '#{authorization.fetch(:role_assignment_id)}'::uuid; " \
          "ALTER TABLE public.role_assignments ENABLE TRIGGER role_assignments_protect_history"
      ],
      [
        "invalidated MFA assurance",
        "UPDATE public.session_mfa_assurances SET invalidated_at = now(), " \
          "invalidation_reference = '#{SecureRandom.uuid}'::uuid, " \
          "updated_at = now() + interval '1 microsecond' " \
          "WHERE id = '#{authorization.fetch(:assurance_id)}'::uuid",
        "ALTER TABLE public.session_mfa_assurances " \
          "DISABLE TRIGGER session_mfa_assurances_protect_history; " \
          "UPDATE public.session_mfa_assurances SET invalidated_at = NULL, " \
          "invalidation_reference = NULL, updated_at = now() " \
          "WHERE id = '#{authorization.fetch(:assurance_id)}'::uuid; " \
          "ALTER TABLE public.session_mfa_assurances " \
          "ENABLE TRIGGER session_mfa_assurances_protect_history"
      ]
    ]

    checks.each do |label, invalidate_sql, restore_sql|
      invalidated = false
      with_runtime_login(database, username, password) do |runtime|
        runtime.exec("BEGIN")
        context = open_catalog_category_mutation(runtime, references:, authorization:)
        database.execute(invalidate_sql)
        invalidated = true
        expect_sqlstate(
          runtime,
          "SELECT public.catalog_lock_runtime_authorization('#{context}'::uuid)",
          "42501"
        )
      rescue PG::Error => error
        raise error.class, "#{label}: #{error.message}", error.backtrace
      ensure
        runtime.exec("ROLLBACK") if runtime.transaction_status != PG::PQTRANS_IDLE
        database.execute(restore_sql) if invalidated
      end
    end
  end

  def exercise_rejected_runtime_catalog_receipts(runtime, references:, authorization:)
    old_event_id = append_old_catalog_receipt(runtime, references:, authorization:)
    expect_catalog_receipt_rejected(
      runtime, references:, authorization:, completion_event_id: old_event_id
    )
    expect_catalog_receipt_rejected(
      runtime, references:, authorization:, completion_event_id: SecureRandom.uuid
    )
    expect_catalog_receipt_rejected(
      runtime, references:, authorization:, event_override: { "after_state" => "{}" }
    )
    expect_catalog_receipt_rejected(
      runtime, references:, authorization:,
      event_override: { "operation" => "category_update" }
    )
    expect_catalog_receipt_rejected(
      runtime, references:, authorization:,
      event_organization_id: references.fetch(:other_organization_id)
    )
    expect_catalog_receipt_rejected(
      runtime, references:, authorization:, event_target_id: SecureRandom.uuid
    )
    expect_catalog_receipt_rejected(
      runtime, references:, authorization:, complete_twice: true
    )
    [
      [ { producer_key: "catalog.wrong_producer" }, "AUE01" ],
      [ { event_type: "catalog.wrong_type" }, "AUE01" ],
      [ { event_version: 1 }, "AUE01" ],
      [ { outcome: "failed" }, "22023" ]
    ].each do |append_override, expected_sqlstate|
      expect_catalog_receipt_rejected(
        runtime, references:, authorization:, append_override:,
        expected_append_sqlstate: expected_sqlstate
      )
    end
    expect_deferred_catalog_receipt_failure(runtime, references:, authorization:)
    expect_deferred_catalog_receipt_failure(
      runtime, references:, authorization:, nested_savepoint: true
    )
  end

  def append_old_catalog_receipt(runtime, references:, authorization:)
    event_id = SecureRandom.uuid
    target_id = SecureRandom.uuid
    metadata = PG::Connection.escape_string(JSON.generate(
      "operation" => "category_create",
      "brand_reference" => references.fetch(:brand_id),
      "branch_reference" => "none",
      "capability" => "catalog.category.manage",
      "assurance_reference" => authorization.fetch(:assurance_id),
      "role_assignment_reference" => authorization.fetch(:role_assignment_id),
      "before_state" => "null",
      "after_state" => "{}",
      "reason" => "none"
    ))
    runtime.exec(<<~SQL)
      SELECT * FROM public.audit_evidence_append_organization_event(
        '#{event_id}'::uuid, '#{references.fetch(:organization_id)}'::uuid,
        'a4000000-0000-4000-8000-000000000101'::uuid, 'security_critical'::varchar,
        'catalog.commercial_administration'::varchar, 'old-receipt/#{target_id}'::varchar,
        'catalog.category.changed'::varchar, 1::smallint, now(),
        '#{authorization.fetch(:actor_id)}'::uuid, '#{authorization.fetch(:session_id)}'::uuid,
        '#{authorization.fetch(:correlation_id)}'::uuid, NULL::uuid,
        'catalog.category'::varchar, '#{target_id}'::uuid, 'succeeded'::varchar,
        '#{metadata}'::jsonb
      )
    SQL
    event_id
  end

  def expect_catalog_receipt_rejected(
    runtime, references:, authorization:, completion_event_id: nil,
    event_override: {}, append_override: {}, expected_append_sqlstate: "AUE01",
    event_organization_id: references.fetch(:organization_id), event_target_id: nil,
    complete_twice: false
  )
    category_id = SecureRandom.uuid
    context = nil
    runtime.exec("BEGIN")
    context = open_catalog_category_mutation(runtime, references:, authorization:)
    runtime.exec_params("SELECT public.catalog_lock_runtime_authorization($1::uuid)", [ context ])
    runtime.exec(<<~SQL)
      INSERT INTO public.categories (
        id, brand_id, code, name, position, lifecycle_status, lock_version, created_at, updated_at
      ) VALUES (
        '#{category_id}', '#{references.fetch(:brand_id)}', 'REJECT#{category_id.delete('-').first(12).upcase}',
        'Rejected Runtime', 0, 'draft', 0, now(), now()
      )
    SQL
    evidence = runtime.exec_params(
      "SELECT * FROM public.catalog_runtime_mutation_evidence($1::uuid)", [ context ]
    ).first

    unless completion_event_id
      metadata_values = {
        "operation" => "category_create",
        "brand_reference" => references.fetch(:brand_id),
        "branch_reference" => "none",
        "capability" => "catalog.category.manage",
        "assurance_reference" => authorization.fetch(:assurance_id),
        "role_assignment_reference" => authorization.fetch(:role_assignment_id),
        "mutation_attempt_id" => context,
        "before_state" => evidence.fetch("before_state"),
        "before_state_digest" => evidence.fetch("before_state_digest"),
        "after_state" => evidence.fetch("after_state"),
        "after_state_digest" => evidence.fetch("after_state_digest"),
        "reason" => "none"
      }.merge(event_override)
      metadata = PG::Connection.escape_string(JSON.generate(metadata_values))
      producer_key = append_override.fetch(:producer_key, "catalog.commercial_administration")
      event_type = append_override.fetch(:event_type, "catalog.category.changed")
      event_version = append_override.fetch(:event_version, 2)
      outcome = append_override.fetch(:outcome, "succeeded")
      append_sql = <<~SQL
        SELECT * FROM public.audit_evidence_append_organization_event(
          '#{context}'::uuid, '#{event_organization_id}'::uuid,
          'b4000000-0000-4000-8000-000000000101'::uuid, 'security_critical'::varchar,
          '#{producer_key}'::varchar, '#{evidence.fetch("stable_attempt_key")}'::varchar,
          '#{event_type}'::varchar, #{event_version}::smallint, now(),
          '#{authorization.fetch(:actor_id)}'::uuid, '#{authorization.fetch(:session_id)}'::uuid,
          '#{authorization.fetch(:correlation_id)}'::uuid, NULL::uuid,
          'catalog.category'::varchar, '#{event_target_id || category_id}'::uuid, '#{outcome}'::varchar,
          '#{metadata}'::jsonb
        )
      SQL
      if append_override.empty?
        runtime.exec(append_sql)
        completion_sql =
          "SELECT public.catalog_complete_runtime_mutation('#{context}'::uuid, '#{context}'::uuid)"
        if complete_twice
          runtime.exec(completion_sql)
          expect_sqlstate(runtime, completion_sql, "42501")
        else
          expect_sqlstate(runtime, completion_sql, "42501")
        end
      else
        expect_sqlstate(runtime, append_sql, expected_append_sqlstate)
      end
    else
      expect_sqlstate(
        runtime,
        "SELECT public.catalog_complete_runtime_mutation(" \
          "'#{context}'::uuid, '#{completion_event_id}'::uuid)",
        "42501"
      )
    end
  ensure
    runtime.exec("ROLLBACK") if runtime.transaction_status != PG::PQTRANS_IDLE
    expect(runtime.exec_params(
      "SELECT count(*) FROM public.categories WHERE id = $1::uuid", [ category_id ]
    ).getvalue(0, 0)).to eq("0") if category_id
  end

  def expect_deferred_catalog_receipt_failure(
    runtime, references:, authorization:, nested_savepoint: false
  )
    category_id = SecureRandom.uuid
    runtime.exec("BEGIN")
    runtime.exec("SAVEPOINT nested_catalog_mutation") if nested_savepoint
    context = open_catalog_category_mutation(runtime, references:, authorization:)
    runtime.exec_params("SELECT public.catalog_lock_runtime_authorization($1::uuid)", [ context ])
    runtime.exec(<<~SQL)
      INSERT INTO public.categories (
        id, brand_id, code, name, position, lifecycle_status, lock_version, created_at, updated_at
      ) VALUES (
        '#{category_id}', '#{references.fetch(:brand_id)}',
        'DEFERRED#{category_id.delete('-').first(12).upcase}',
        'Deferred Runtime', 0, 'draft', 0, now(), now()
      )
    SQL
    runtime.exec("RELEASE SAVEPOINT nested_catalog_mutation") if nested_savepoint
    expect_sqlstate(runtime, "COMMIT", "42501")
    expect(runtime.exec_params(
      "SELECT count(*) FROM public.categories WHERE id = $1::uuid", [ category_id ]
    ).getvalue(0, 0)).to eq("0")
  ensure
    runtime.exec("ROLLBACK") if runtime.transaction_status != PG::PQTRANS_IDLE
  end

  def open_catalog_category_mutation(runtime, references:, authorization:)
    runtime.exec_params(
      <<~SQL,
        SELECT public.catalog_open_runtime_mutation(
          'category_create', $1::varchar, $2::uuid, $3::uuid, NULL::uuid,
          $4::uuid, $5::uuid, $6::uuid, $7::uuid, $8::uuid, NULL::uuid
        ) AS context_id
      SQL
      [
        authorization.fetch(:session_secret), references.fetch(:organization_id),
        references.fetch(:brand_id), authorization.fetch(:actor_id),
        authorization.fetch(:session_id), authorization.fetch(:correlation_id),
        authorization.fetch(:assurance_id), authorization.fetch(:role_assignment_id)
      ]
    ).first.fetch("context_id")
  end

  def append_sql(ids)
    <<~SQL
      SELECT * FROM public.audit_evidence_append_organization_event(
        '#{ids.fetch(:event_id)}'::uuid, '#{ids.fetch(:organization_id)}'::uuid,
        '#{ids.fetch(:registration_id)}'::uuid, 'atomic_fail_closed'::varchar,
        'security.provisioning'::varchar, 'provisioning-attempt'::varchar,
        'security.provisioned'::varchar, 1::smallint, '2026-12-01T00:00:00Z'::timestamptz,
        '#{ids.fetch(:actor_id)}'::uuid, NULL::uuid, NULL::uuid, NULL::uuid,
        NULL::varchar, NULL::uuid, 'recorded'::varchar, '{}'::jsonb
      )
    SQL
  end

  def install_restore_generation(database)
    generation = SecureRandom.uuid
    attestation = Platform::RestoreControl::Domain::TargetGenerationAttestation.new(
      target_identity: "security-test",
      target_generation: generation,
      environment_identity: "local.security-proof",
      database_system_identity: "postgres.security-proof",
      storage_identity: "database.security-test",
      postgresql_version: "18.7",
      observer_identity: "database.security.spec"
    )
    encoded_attestation = PG::Connection.escape_string(JSON.generate(attestation.to_h))
    database.execute(<<~SQL)
      INSERT INTO restore_control.generations (
        target_identity, target_generation, fencing_token, state, producer_identity,
        target_attestation, created_at
      ) VALUES (
        'security-test', '#{generation}'::uuid, 1, 'quarantined', 'acceptance',
        '#{encoded_attestation}'::jsonb, now()
      )
    SQL
  end

  def with_runtime_login(database, username, password)
    configuration = database.rails_configuration(username:, password:)
    connection = PG.connect(
      host: configuration.fetch(:host), port: configuration.fetch(:port),
      dbname: configuration.fetch(:database), user: username, password:
    )
    yield connection
  ensure
    connection&.close
  end

  def exercise_controller_restore_lifecycle(ledger:, target_generation:, target_attestation:, fencing_token:)
    producer_identity = "security.provisioning"
    authenticator = Platform::RestoreControl::Infrastructure::HmacProducerAuthenticator.new(
      producer_identity => "security-provisioning-test-secret"
    )
    now = Time.utc(2026, 12, 2, 0, 0, 1)
    control = Platform::RestoreControl::Application::ControlPlane.new(
      ledger: ledger,
      authenticator: authenticator,
      clock: -> { now += 1 }
    )
    attempt_id = SecureRandom.uuid
    invocation_id = SecureRandom.uuid
    evidence_manifest_id = SecureRandom.uuid
    restore_plan = Platform::RestoreControl::Application::RestorePlan.new(
      source_artifact: Platform::RestoreControl::Domain::SourceArtifactDescriptor.new(
        kind: "structure_sql",
        identity: "repository.structure_sql",
        content_digest: "a" * 64,
        byte_size: 42
      ),
      target_attestation: target_attestation
    )
    control.start_attempt(
      attempt_id: attempt_id,
      invocation_id: invocation_id,
      target_identity: "controller-function-test",
      target_generation: target_generation,
      fencing_token: fencing_token,
      restore_class: "structure_sql",
      producer_identity: producer_identity,
      restore_plan: restore_plan,
      evidence_manifest_id: evidence_manifest_id
    )
    control.begin_restore(attempt_id: attempt_id)
    control.begin_validation(attempt_id: attempt_id)
    Platform::RestoreControl::Infrastructure::PostgresqlLedger::REQUIRED_EVIDENCE.each do |evidence_type|
      attributes = {
        evidence_id: "#{evidence_type}-controller-proof",
        evidence_type: evidence_type,
        attempt_id: attempt_id,
        invocation_id: invocation_id,
        target_generation: target_generation,
        producer_identity: producer_identity,
        collected_at: now,
        requirement: "required",
        validation_outcome: "passed",
        tool_metadata: { "tool" => "security-proof", "version" => "1" }
      }
      content = "#{evidence_type}:pass"
      control.record_evidence(
        **attributes,
        content: content,
        provenance_signature: authenticator.sign(**attributes, content: content)
      )
    end
    control.complete(attempt_id: attempt_id)
    expect(control.promote(
      attempt_id: attempt_id,
      target_generation: target_generation,
      fencing_token: fencing_token
    )).to be(true)
    expect(control.accepted_generation(
      target_identity: "controller-function-test",
      target_generation: target_generation
    )).to include("state" => "accepted")
  end

  def expect_sqlstate(connection, sql, expected)
    connection.exec(sql)
    raise "expected PostgreSQL denial"
  rescue PG::Error => error
    expect(error.result.error_field(PG::Result::PG_DIAG_SQLSTATE)).to eq(expected)
  end

  def expect_sqlstate_as(database, role, sql, expected)
    database.execute_as(role, sql)
    raise "expected PostgreSQL denial"
  rescue PG::Error => error
    expect(error.result.error_field(PG::Result::PG_DIAG_SQLSTATE)).to eq(expected)
  end

  def quoted(value)
    PG::Connection.quote_ident(value)
  end
end
