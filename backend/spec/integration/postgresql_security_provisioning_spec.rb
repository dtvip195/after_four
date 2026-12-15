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
      runtime_authorization = install_catalog_runtime_authorization_fixture(database, references: ids)
      catalog_ids = install_catalog_security_fixture(
        database,
        references: ids,
        actor_id: runtime_authorization.fetch(:actor_id)
      )
      preparation_ids = install_preparation_security_fixture(
        database,
        references: ids,
        actor_id: runtime_authorization.fetch(:actor_id),
        catalog: catalog_ids
      )
      bank_ids = install_bank_reconciliation_security_fixture(
        database,
        references: ids,
        actor_id: runtime_authorization.fetch(:actor_id),
        catalog: catalog_ids
      )
      manifest = security_manifest(database)
      database.track_owned_roles!(*manifest.roles.values)

      database.with_sql_connection do |connection|
        provisioner(connection, manifest).apply!
        expect(verifier(connection, manifest).call).to be_success
      end
      password = SecureRandom.hex(32)
      worker_password = SecureRandom.hex(32)
      identity_password = SecureRandom.hex(32)
      backup_password = SecureRandom.hex(32)
      restore_password = SecureRandom.hex(32)
      database.execute(<<~SQL)
        ALTER ROLE #{quoted(manifest.fetch(:runtime))} PASSWORD '#{password}';
        ALTER ROLE #{quoted(manifest.fetch(:preparation_worker))} PASSWORD '#{worker_password}';
        ALTER ROLE #{quoted(manifest.fetch(:identity_authentication_executor))} PASSWORD '#{identity_password}';
        ALTER ROLE #{quoted(manifest.fetch(:backup_reader))} PASSWORD '#{backup_password}';
        ALTER ROLE #{quoted(manifest.fetch(:restore_controller))} PASSWORD '#{restore_password}';
      SQL
      exercise_identity_authentication_executor(
        database,
        manifest.fetch(:identity_authentication_executor),
        identity_password,
        references: ids,
        authorization: runtime_authorization
      )
      exercise_backup_reader(database, manifest.fetch(:backup_reader), backup_password)
      with_runtime_login(database, manifest.fetch(:runtime), password) do |runtime|
        expect(runtime.exec("SELECT session_user, current_user").first.values).to eq(
          [ manifest.fetch(:runtime), manifest.fetch(:runtime) ]
        )
        appended = runtime.exec(append_sql(ids)).first
        expect(appended.fetch("disposition")).to eq("inserted_in_current_transaction")
        expect_sqlstate(runtime, "SELECT * FROM public.organization_audit_events", "42501")
        expect_sqlstate(runtime, "UPDATE public.organization_audit_events SET outcome = 'changed'", "42501")
        expect(runtime.exec("SELECT count(*) FROM public.role_assignments").getvalue(0, 0)).to eq("3")
        expect_sqlstate(
          runtime,
          "UPDATE public.authentication_sessions " \
            "SET secret_verifier_digest = repeat('0', 64) WHERE false",
          "42501"
        )
        expect_sqlstate(
          runtime,
          "SELECT * FROM public.preparation_settlement_contexts",
          "42501"
        )
        expect_sqlstate(
          runtime,
          "INSERT INTO public.preparation_settlement_contexts DEFAULT VALUES",
          "42501"
        )
        expect_sqlstate(
          runtime,
          "UPDATE public.preparation_settlement_contexts SET completed_at = now() WHERE false",
          "42501"
        )
        expect_sqlstate(
          runtime,
          "SELECT public.preparation_create_settlement_handoff('#{SecureRandom.uuid}'::uuid)",
          "42501"
        )
        expect_sqlstate(
          runtime,
          "UPDATE public.payments SET updated_at = updated_at WHERE false",
          "42501"
        )
        expect_sqlstate(runtime, "INSERT INTO public.payment_attempts DEFAULT VALUES", "42501")
        expect_sqlstate(runtime, "SELECT * FROM public.payment_refunds", "42501")
        expect_sqlstate(runtime, "INSERT INTO public.payment_refunds DEFAULT VALUES", "42501")
        expect_sqlstate(
          runtime,
          "UPDATE public.payment_refunds SET status = 'succeeded' WHERE false",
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
        expect_sqlstate(runtime, "INSERT INTO public.role_assignments DEFAULT VALUES", "23502")
        expect_sqlstate(runtime, "DELETE FROM public.role_assignments WHERE false", "42501")
        expect_sqlstate(runtime, "INSERT INTO public.session_mfa_assurances DEFAULT VALUES", "42501")
        expect_sqlstate(
          runtime,
          "UPDATE public.session_mfa_assurances " \
            "SET expires_at = expires_at + interval '1 hour' WHERE false",
          "42501"
        )
        %w[
          business_action_assurances business_authentication_events
          business_webauthn_accounts business_webauthn_ceremonies
          business_webauthn_credentials
        ].each do |table|
          expect_sqlstate(runtime, "SELECT * FROM public.#{table}", "42501")
          expect_sqlstate(runtime, "INSERT INTO public.#{table} DEFAULT VALUES", "42501")
          expect_sqlstate(runtime, "UPDATE public.#{table} SET user_id = user_id WHERE false", "42501")
        end
        expect_sqlstate(
          runtime,
          "SELECT * FROM public.identity_business_webauthn_authentication_context(" \
            "'#{ids.fetch(:organization_id)}'::uuid, 'security-owner', " \
            "'#{ids.fetch(:branch_id)}'::uuid)",
          "42501"
        )
        expect_sqlstate(
          runtime,
          "SELECT public.identity_revoke_business_webauthn_for_recovery(" \
            "'#{runtime_authorization.fetch(:actor_id)}'::uuid, " \
            "'#{SecureRandom.uuid}'::uuid, now())",
          "42883"
        )
        expect_sqlstate(
          runtime,
          "SELECT public.identity_revoke_business_webauthn_for_recovery(" \
            "'#{runtime_authorization.fetch(:actor_id)}'::uuid, " \
            "'#{ids.fetch(:brand_id)}'::uuid, '#{SecureRandom.uuid}'::uuid, " \
            "'#{SecureRandom.uuid}'::uuid, '#{SecureRandom.uuid}'::uuid, " \
            "repeat('0', 64), now())",
          "42501"
        )
        expect_sqlstate(
          runtime,
          "SELECT public.identity_issue_authentication_session(" \
            "'#{runtime_authorization.fetch(:actor_id)}'::uuid, '#{SecureRandom.uuid}'::uuid, " \
            "repeat('0', 64), repeat('1', 64), now())",
          "42883"
        )
        expect_sqlstate(
          runtime,
          "SELECT * FROM public.identity_authenticate_credentials(" \
            "'#{ids.fetch(:organization_id)}'::uuid, 'security-owner', 'forbidden')",
          "42501"
        )
        authenticated = runtime.exec_params(
          "SELECT * FROM public.identity_authenticate_session($1::uuid, $2::varchar)",
          [ runtime_authorization.fetch(:session_id), runtime_authorization.fetch(:session_secret) ]
        ).first
        expect(authenticated.fetch("user_id")).to eq(runtime_authorization.fetch(:actor_id))
        validated = runtime.exec_params(
          "SELECT * FROM public.identity_validate_session($1::uuid, $2::varchar)",
          [ runtime_authorization.fetch(:session_id), runtime_authorization.fetch(:session_secret) ]
        ).first
        expect(validated.fetch("user_id")).to eq(runtime_authorization.fetch(:actor_id))
        expect(runtime.exec_params(
          "SELECT public.identity_verify_session_csrf(" \
            "$1::uuid, $2::uuid, $3::varchar, $4::varchar) AS verified",
          [
            runtime_authorization.fetch(:session_id),
            runtime_authorization.fetch(:actor_id),
            runtime_authorization.fetch(:session_secret),
            runtime_authorization.fetch(:csrf_token)
          ]
        ).first.fetch("verified")).to eq("t")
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
        exercise_catalog_active_lockout(
          runtime,
          database:,
          references: ids,
          authorization: runtime_authorization
        )
        expect_fabricated_catalog_append_rejected(
          runtime,
          references: ids,
          authorization: runtime_authorization
        )
        exercise_authorized_runtime_category_create(
          runtime,
          references: ids,
          authorization: runtime_authorization
        )
        exercise_runtime_assortment_envelopes(
          runtime, database:,
          references: ids.merge(catalog_ids),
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
              id, organization_id, brand_id, branch_id, variant_id, created_by_actor_id,
              creation_request_id,
              amount_minor, currency_code, lifecycle_status, effective_from, submitted_at,
              published_at, publication_decision_reference, lock_version, created_at, updated_at
            ) VALUES (
              '#{SecureRandom.uuid}', '#{ids.fetch(:organization_id)}', '#{catalog_ids.fetch(:brand_id)}',
              '#{catalog_ids.fetch(:branch_id)}', '#{catalog_ids.fetch(:variant_id)}',
              '#{runtime_authorization.fetch(:actor_id)}', '#{SecureRandom.uuid}',
              23000, 'VND', 'published', now(), now(), now(), '#{SecureRandom.uuid}', 0, now(), now()
            )
          SQL
          "23514"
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
        runtime_order_id = SecureRandom.uuid
        expect_sqlstate(
          runtime,
          runtime_order_insert_sql(
            id: runtime_order_id, branch_id: catalog_ids.fetch(:branch_id),
            actor_id: runtime_authorization.fetch(:actor_id), number: "AF-RUNTIME-PROOF"
          ),
          "42501"
        )
        perform_runtime_order_creation(
          runtime, references: ids, authorization: runtime_authorization,
          order_id: runtime_order_id, number: "AF-RUNTIME-PROOF"
        )
        expect_sqlstate(
          runtime,
          "UPDATE public.orders SET total_amount = 1 " \
            "WHERE id = '#{runtime_order_id}'::uuid",
          "23514"
        )
        expect(runtime.exec(
          "SELECT total_amount FROM public.orders WHERE id = '#{runtime_order_id}'::uuid"
        ).getvalue(0, 0)).to eq("0")
        expect_sqlstate(
          runtime,
          <<~SQL,
            INSERT INTO public.preparation_dispatches (
              id, order_id, payment_id, branch_id, status, idempotency_key,
              requested_at, lock_version, created_at, updated_at
            ) VALUES (
              '#{SecureRandom.uuid}', '#{preparation_ids.fetch(:unpaid_order_id)}',
              '#{preparation_ids.fetch(:unpaid_payment_id)}',
              '#{ids.fetch(:branch_id)}', 'pending',
              'hostile-runtime-dispatch-#{preparation_ids.fetch(:unpaid_payment_id)}',
              now(), 0, now(), now()
            )
          SQL
          "42501"
        )
        expect_sqlstate(
          runtime,
          <<~SQL,
            INSERT INTO public.outbox_events (
              id, event_key, event_type, aggregate_type, aggregate_id, payload,
              status, delivery_attempts, occurred_at, available_at, created_at, updated_at
            ) VALUES (
              '#{SecureRandom.uuid}', 'preparation.dispatch_requested:#{SecureRandom.uuid}',
              'preparation.dispatch_requested', 'PreparationDispatch', '#{SecureRandom.uuid}',
              jsonb_build_object(
                'order_id', '#{preparation_ids.fetch(:unpaid_order_id)}',
                'payment_id', '#{preparation_ids.fetch(:unpaid_payment_id)}',
                'branch_id', '#{ids.fetch(:branch_id)}'
              ),
              'pending', 0, now(), now(), now(), now()
            )
          SQL
          "42501"
        )
        %w[
          authentication_sessions catalog_branch_assortments catalog_branch_menus
          catalog_modifier_applications catalog_modifier_groups catalog_modifier_options
          catalog_price_versions categories employees order_operation_receipts
          order_repricing_acceptances orders outbox_events
          payment_attempts payment_review_cases payments preparation_dispatch_attempts preparation_dispatches
          product_variants products users
        ].each do |retained_table|
          expect_sqlstate(runtime, "DELETE FROM public.#{retained_table} WHERE false", "42501")
        end
      end
      exercise_workforce_assignment_fencing(
        database,
        manifest.fetch(:runtime),
        password,
        authorization: runtime_authorization.fetch(:staff),
        organization_id: ids.fetch(:organization_id),
        preparation: preparation_ids
      )
      exercise_authorized_runtime_settlement_handoff(
        database,
        manifest.fetch(:runtime),
        password,
        authorization: runtime_authorization,
        organization_id: ids.fetch(:organization_id),
        preparation: preparation_ids
      )
      exercise_authorized_runtime_refund(
        database,
        manifest.fetch(:runtime),
        password,
        authorization: runtime_authorization,
        organization_id: ids.fetch(:organization_id),
        preparation: preparation_ids
      )
      exercise_authorized_runtime_payment_activity(
        database,
        manifest.fetch(:runtime),
        password,
        authorization: runtime_authorization,
        organization_id: ids.fetch(:organization_id),
        preparation: preparation_ids
      )
      exercise_authorized_runtime_bank_reconciliation(
        database,
        manifest.fetch(:runtime),
        password,
        authorization: runtime_authorization,
        organization_id: ids.fetch(:organization_id),
        bank: bank_ids
      )
      with_runtime_login(database, manifest.fetch(:preparation_worker), worker_password) do |worker|
        expect(worker.exec("SELECT count(*) FROM public.orders").getvalue(0, 0)).to be_a(String)
        expect(worker.exec("SELECT count(*) FROM public.preparation_dispatches").getvalue(0, 0))
          .to be_a(String)
        expect_sqlstate(
          worker,
          "SELECT lease_token FROM public.preparation_dispatch_attempts LIMIT 1",
          "42501"
        )
        expect_sqlstate(worker, "UPDATE public.orders SET total_amount = 0 WHERE false", "42501")
        expect_sqlstate(worker, "UPDATE public.payments SET target_amount = 0 WHERE false", "42501")
        expect_sqlstate(worker, "INSERT INTO public.payments DEFAULT VALUES", "42501")
        expect_sqlstate(worker, "DELETE FROM public.preparation_dispatches WHERE false", "42501")
        expect_sqlstate(
          worker,
          "UPDATE public.preparation_dispatches SET status = 'dispatched', dispatched_at = now() " \
            "WHERE id = '#{preparation_ids.fetch(:dispatch_id)}'::uuid",
          "42501"
        )
        expect_sqlstate(
          worker,
          "UPDATE public.outbox_events SET status = 'published', published_at = now() " \
            "WHERE id = '#{preparation_ids.fetch(:outbox_event_id)}'::uuid",
          "42501"
        )
        expect_sqlstate(
          worker,
          "INSERT INTO public.preparation_dispatch_attempts DEFAULT VALUES",
          "42501"
        )
        expect_sqlstate(worker, "UPDATE public.preparation_tickets SET status = 'queued' WHERE false", "42501")
        expect_sqlstate(worker, "UPDATE public.preparation_items SET status = 'queued' WHERE false", "42501")
        expect_sqlstate(worker, "SELECT * FROM public.organization_audit_events", "42501")
        expect_sqlstate(worker, "SELECT * FROM public.preparation_settlement_contexts", "42501")
        expect_sqlstate(
          worker,
          "INSERT INTO public.preparation_settlement_contexts DEFAULT VALUES",
          "42501"
        )
        expect_sqlstate(
          worker,
          "SELECT public.preparation_create_settlement_handoff('#{SecureRandom.uuid}'::uuid)",
          "42501"
        )
        expect(worker.exec(<<~SQL).getvalue(0, 0)).to eq("false")
          SELECT has_function_privilege(
            current_user,
            'public.audit_evidence_append_system_organization_event(uuid,uuid,uuid,varchar,varchar,varchar,varchar,smallint,timestamptz,varchar,smallint,uuid,uuid,uuid,varchar,uuid,varchar,jsonb)'::regprocedure,
            'EXECUTE'
          )::text
        SQL
        expect(worker.exec(<<~SQL).getvalue(0, 0)).to eq("true")
          SELECT has_function_privilege(
            current_user,
            'public.preparation_append_intake_audit(uuid,uuid,uuid,uuid,varchar,varchar,varchar,varchar,smallint,timestamptz,varchar,smallint,uuid,uuid,uuid,varchar,uuid,varchar,jsonb)'::regprocedure,
            'EXECUTE'
          )::text
        SQL
        expect_sqlstate(
          worker,
          <<~SQL,
            SELECT * FROM public.preparation_append_intake_audit(
              '#{SecureRandom.uuid}'::uuid, '#{SecureRandom.uuid}'::uuid,
              '#{ids.fetch(:organization_id)}'::uuid,
              'c5000000-0000-4000-8000-000000000201'::uuid,
              'security_critical', 'preparation.dispatch_consumer',
              'preparation/ticket_created/#{preparation_ids.fetch(:dispatch_id)}',
              'preparation.ticket.created', 1::smallint, now(),
              'preparation.dispatch_consumer', 1::smallint,
              '#{preparation_ids.fetch(:outbox_event_id)}'::uuid,
              '#{preparation_ids.fetch(:dispatch_id)}'::uuid,
              '#{preparation_ids.fetch(:outbox_event_id)}'::uuid,
              'preparation.ticket', '#{SecureRandom.uuid}'::uuid, 'succeeded', '{}'::jsonb
            )
          SQL
          "42501"
        )
      end
      exercise_hostile_worker_recovery_boundary(
        database,
        manifest.fetch(:preparation_worker),
        worker_password,
        order_id: preparation_ids.fetch(:unpaid_order_id)
      )
      exercise_authorized_preparation_worker_intake(
        database,
        manifest.fetch(:preparation_worker),
        worker_password,
        preparation: preparation_ids
      )
      exercise_existing_ticket_confirmation_evidence(
        database,
        manifest.fetch(:preparation_worker),
        worker_password,
        preparation: preparation_ids
      )
      pos2d_fixture = prepare_pos2d_runtime_fixture(
        database,
        references: ids,
        catalog: catalog_ids,
        authorization: runtime_authorization
      )
      exercise_pos2d_runtime_integrity(
        database,
        manifest.fetch(:runtime),
        password,
        references: ids,
        authorization: runtime_authorization,
        fixture: pos2d_fixture
      )
      exercise_concurrent_order_transition_acceptance(
        database,
        manifest.fetch(:runtime),
        password,
        references: ids,
        authorization: runtime_authorization,
        fixture: pos2d_fixture
      )
      exercise_concurrent_order_item_transfer_rejection(
        database,
        manifest.fetch(:runtime),
        password,
        references: ids,
        authorization: runtime_authorization,
        fixture: pos2d_fixture
      )
      exercise_catalog_authorization_locked_revocation_race(
        database,
        manifest.fetch(:runtime),
        password,
        references: ids,
        authorization: runtime_authorization.fetch(:locked_race)
      )
      exercise_catalog_authorization_locked_invalidation_races(
        database,
        manifest.fetch(:runtime),
        password,
        references: ids,
        authorization: runtime_authorization
      )
      exercise_mfa_expiration_during_open_catalog_transaction(
        database,
        manifest.fetch(:runtime),
        password,
        references: ids,
        authorization: runtime_authorization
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
        expect(reader_count).to eq("35")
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
      authorization = install_catalog_runtime_authorization_fixture(database, references:)
      catalog = install_catalog_security_fixture(
        database,
        references:,
        actor_id: authorization.fetch(:actor_id)
      )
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
        credential_connection_class: identity_connection,
        session_connection_class: ActiveRecord::Base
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
          "X-CSRF-Token" => authorization.fetch(:csrf_token)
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
        "X-CSRF-Token" => authorization.fetch(:csrf_token),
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

      request.post(
        price_path,
        params: { data: price_params.fetch(:data).merge(amount_minor: "33001") },
        headers: price_headers,
        as: :json
      )
      expect(request.response).to have_http_status(:conflict)

      second_owner = authorization.fetch(:second_owner)
      second_owner_headers = {
        "Cookie" => "after_four_session=#{second_owner.fetch(:session_id)}." \
          "#{second_owner.fetch(:session_secret)}",
        "Origin" => "http://localhost:5173",
        "X-CSRF-Token" => second_owner.fetch(:csrf_token),
        "Idempotency-Key" => price_request_id
      }
      request.post(price_path, params: price_params, headers: second_owner_headers, as: :json)
      expect(request.response).to have_http_status(:created)
      expect(request.response.headers.fetch("Idempotent-Replayed")).to eq("false")
      second_owner_price_body = request.response.parsed_body
      expect(second_owner_price_body.dig("data", "id")).not_to eq(price_body.dig("data", "id"))
      expect(second_owner_price_body.dig("meta", "audit_event_id"))
        .not_to eq(price_body.dig("meta", "audit_event_id"))

      request.post(price_path, params: price_params, headers: second_owner_headers, as: :json)
      expect(request.response).to have_http_status(:created)
      expect(request.response.headers.fetch("Idempotent-Replayed")).to eq("true")
      expect(request.response.parsed_body.dig("data", "id"))
        .to eq(second_owner_price_body.dig("data", "id"))
      expect(request.response.parsed_body.dig("meta", "audit_event_id"))
        .to eq(second_owner_price_body.dig("meta", "audit_event_id"))

      request.post(
        price_path,
        params: { data: price_params.fetch(:data).merge(amount_minor: "33002") },
        headers: second_owner_headers,
        as: :json
      )
      expect(request.response).to have_http_status(:conflict)

      other_price_headers = price_headers.merge("Idempotency-Key" => SecureRandom.uuid)
      request.post(
        price_path,
        params: { data: price_params.fetch(:data).merge(amount_minor: "34000") },
        headers: other_price_headers,
        as: :json
      )
      expect(request.response).to have_http_status(:created)
      other_price_event = request.response.parsed_body.dig("meta", "audit_event_id")

      replay_connection = ActiveRecord::Base.connection.raw_connection
      replay_connection.exec("BEGIN")
      replay_context = replay_connection.exec_params(
        <<~SQL,
          SELECT public.catalog_open_runtime_mutation(
            'price_create', $1::varchar, $2::uuid, $3::uuid, $4::uuid,
            $5::uuid, $6::uuid, $7::uuid, $8::uuid, $9::uuid, NULL::uuid, $10::varchar
          ) AS context_id
        SQL
        [
          authorization.fetch(:session_secret), references.fetch(:organization_id),
          references.fetch(:brand_id), references.fetch(:branch_id),
          authorization.fetch(:actor_id), authorization.fetch(:session_id),
          authorization.fetch(:correlation_id), authorization.fetch(:price_assurance_id),
          authorization.fetch(:role_assignment_id), price_request_id
        ]
      ).first.fetch("context_id")
      replay_connection.exec_params(
        "SELECT public.catalog_lock_runtime_authorization($1::uuid)", [ replay_context ]
      )
      expect_sqlstate(
        replay_connection,
        "SELECT public.catalog_complete_runtime_mutation(" \
          "'#{replay_context}'::uuid, '#{other_price_event}'::uuid)",
        "42501"
      )
      replay_connection.exec("ROLLBACK")

      assortment_path = "/api/v1/brands/#{references.fetch(:brand_id)}/branches/" \
        "#{references.fetch(:branch_id)}/catalog/assortment"
      assortment_headers = price_headers.except("Idempotency-Key")
      assortment_params = {
        data: {
          variant_id: catalog.fetch(:variant_id),
          included: true,
          available: true,
          position: 4
        }
      }
      request.put(
        assortment_path, params: assortment_params, headers: assortment_headers, as: :json
      )
      expect(request.response).to have_http_status(:ok)
      assortment_id = request.response.parsed_body.dig("data", "id")
      first_assortment_event = request.response.parsed_body.dig("meta", "audit_event_id")
      first_assortment_etag = request.response.headers.fetch("ETag")

      no_op_headers = assortment_headers.merge(
        "If-Match" => request.response.headers.fetch("ETag")
      )
      request.put(assortment_path, params: assortment_params, headers: no_op_headers, as: :json)
      expect(request.response).to have_http_status(:ok)
      expect(request.response.headers.fetch("ETag")).to eq(first_assortment_etag)
      no_op_event = request.response.parsed_body.dig("meta", "audit_event_id")

      draft_change_params = {
        data: assortment_params.fetch(:data).merge(position: 5)
      }
      request.put(
        assortment_path,
        params: draft_change_params,
        headers: assortment_headers.merge("If-Match" => request.response.headers.fetch("ETag")),
        as: :json
      )
      expect(request.response).to have_http_status(:ok)
      draft_menu_change_event = request.response.parsed_body.dig("meta", "audit_event_id")
      draft_menu_change_etag = request.response.headers.fetch("ETag")

      ActiveRecord::Base.establish_connection(original_configuration)
      database.execute(<<~SQL)
        UPDATE public.catalog_branch_menus
        SET publication_status = 'published', published_at = now(),
            publication_revision = publication_revision + 1,
            lock_version = lock_version + 1, updated_at = now()
        WHERE branch_id = '#{references.fetch(:branch_id)}'::uuid
      SQL
      ActiveRecord::Base.establish_connection(
        database.rails_configuration(
          username: manifest.fetch(:runtime),
          password: runtime_password
        )
      )
      changed_headers = assortment_headers.merge(
        "If-Match" => draft_menu_change_etag
      )
      changed_params = {
        data: assortment_params.fetch(:data).merge(available: false)
      }
      request.put(assortment_path, params: changed_params, headers: changed_headers, as: :json)
      expect(request.response).to have_http_status(:ok)
      published_menu_change_event = request.response.parsed_body.dig("meta", "audit_event_id")

      ActiveRecord::Base.establish_connection(original_configuration)
      expect(database.execute_as(manifest.fetch(:audit_reader), <<~SQL).getvalue(0, 0)).to eq("2")
        SELECT jsonb_array_length((metadata->>'after_state')::jsonb)
        FROM public.organization_audit_events
        WHERE id = '#{first_assortment_event}'::uuid
      SQL
      expect(database.execute_as(manifest.fetch(:audit_reader), <<~SQL).getvalue(0, 0)).to eq("1")
        SELECT jsonb_array_length((metadata->>'after_state')::jsonb)
        FROM public.organization_audit_events
        WHERE id = '#{no_op_event}'::uuid
      SQL
      expect(database.execute_as(manifest.fetch(:audit_reader), <<~SQL).getvalue(0, 0)).to eq("1")
        SELECT jsonb_array_length((metadata->>'after_state')::jsonb)
        FROM public.organization_audit_events
        WHERE id = '#{draft_menu_change_event}'::uuid
      SQL
      expect(database.execute_as(manifest.fetch(:audit_reader), <<~SQL).getvalue(0, 0)).to eq("2")
        SELECT jsonb_array_length((metadata->>'after_state')::jsonb)
        FROM public.organization_audit_events
        WHERE id = '#{published_menu_change_event}'::uuid
      SQL
      expect(database.query_value(<<~SQL)).to eq("draft")
        SELECT publication_status
        FROM public.catalog_branch_menus
        WHERE branch_id = '#{references.fetch(:branch_id)}'::uuid
      SQL

      expect(database.query_value(
        "SELECT code FROM public.categories WHERE id = '#{category_id}'::uuid"
      )).to eq("RUNTIME-REQUEST")
      expect(database.query_value(<<~SQL)).to eq("category_create")
        SELECT metadata->>'operation'
        FROM public.organization_audit_events
        WHERE id = '#{event_id}'::uuid
      SQL
      expect(database.query_value(<<~SQL)).to eq("2")
        SELECT count(*)
        FROM public.catalog_price_versions
        WHERE organization_id = '#{references.fetch(:organization_id)}'::uuid
          AND creation_request_id = '#{price_request_id}'
      SQL
      expect(database.query_value(<<~SQL)).to eq("2")
        SELECT count(DISTINCT created_by_actor_id)
        FROM public.catalog_price_versions
        WHERE organization_id = '#{references.fetch(:organization_id)}'::uuid
          AND creation_request_id = '#{price_request_id}'
      SQL
      expect(database.query_value(<<~SQL)).to eq(assortment_id)
        SELECT id::text FROM public.catalog_branch_assortments
        WHERE branch_id = '#{references.fetch(:branch_id)}'::uuid
          AND variant_id = '#{catalog.fetch(:variant_id)}'::uuid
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

  it "detects POS 2E completion-function security-mode and search-path drift" do
    DisposableMigrationDatabase.open do |database|
      database.migrate!
      database.execute(Platform::RestoreControl::Infrastructure::PostgresqlSchema::SQL)
      manifest = security_manifest(database)
      database.track_owned_roles!(*manifest.roles.values)

      database.with_sql_connection do |connection|
        provisioner(connection, manifest).apply!
      end
      database.execute(<<~SQL)
        ALTER FUNCTION public.preparation_list_dispatch_candidates(timestamptz, integer)
          SECURITY INVOKER;
        ALTER FUNCTION public.payment_open_settlement_transition(
          varchar, uuid, uuid, bigint, varchar, varchar, uuid, uuid, uuid, uuid,
          uuid, varchar, varchar, uuid, uuid, uuid, uuid, timestamptz, varchar, uuid
        ) RESET ALL;
      SQL

      database.with_sql_connection do |connection|
        violations = verifier(connection, manifest).call.violations.join("\n")
        expect(violations).to include(
          "preparation_list_dispatch_candidates is not SECURITY DEFINER"
        )
        expect(violations).to include("payment_open_settlement_transition search_path differs")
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
    other_brand_id = SecureRandom.uuid
    registration_id = SecureRandom.uuid
    database.execute(<<~SQL)
      BEGIN;
      INSERT INTO public.brands (
        id, organization_id, name, slug, platform_status, platform_metadata,
        lock_version, created_at, updated_at
      ) VALUES (
        '#{other_brand_id}', '#{other_organization_id}', 'Other Security Brand',
        'other-security-#{other_brand_id.delete('-')}', 'active', '{}', 0, now(), now()
      );
      INSERT INTO public.organizations (
        id, brand_id, name, platform_status, platform_metadata,
        lock_version, created_at, updated_at
      ) VALUES (
        '#{other_organization_id}', '#{other_brand_id}', 'Other Security Organization',
        'active', '{}', 0, now(), now()
      );
      COMMIT;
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

  def install_preparation_security_fixture(database, references:, actor_id:, catalog:)
    order_id = SecureRandom.uuid
    item_id = SecureRandom.uuid
    payment_id = SecureRandom.uuid
    dispatch_id = SecureRandom.uuid
    outbox_event_id = SecureRandom.uuid
    unpaid_order_id = SecureRandom.uuid
    unpaid_item_id = SecureRandom.uuid
    unpaid_payment_id = SecureRandom.uuid
    concurrent_order_id = SecureRandom.uuid
    concurrent_item_id = SecureRandom.uuid
    concurrent_payment_id = SecureRandom.uuid
    late_order_id = SecureRandom.uuid
    late_item_id = SecureRandom.uuid
    late_payment_id = SecureRandom.uuid
    now = Time.now.utc.iso8601(6)
    database.execute(<<~SQL)
      INSERT INTO public.orders (
        id, branch_id, created_by_actor_id, order_number, channel, status,
        total_amount, currency_code, creation_idempotency_key,
        confirmation_idempotency_key, confirmed_at, payment_expires_at,
        creation_request_fingerprint, confirmation_request_fingerprint,
        commercial_schema_version,
        lock_version, created_at, updated_at
      ) VALUES (
        '#{order_id}', '#{references.fetch(:branch_id)}', '#{actor_id}',
        'AF-PREP-SECURITY', 'takeaway', 'confirmed', 24000, 'VND',
        'prep-security-#{order_id}', 'prep-confirm-#{order_id}',
        '#{now}'::timestamptz, '#{now}'::timestamptz + interval '5 minutes',
        repeat('1', 64), repeat('2', 64), 2, 0,
        '#{now}'::timestamptz, '#{now}'::timestamptz
      );
      #{owner_item_insert_sql(
        id: item_id,
        order_id: order_id,
        terms: {
          category_id: catalog.fetch(:category_id),
          product_id: catalog.fetch(:product_id),
          variant_id: catalog.fetch(:variant_id),
          price_version_id: catalog.fetch(:published_price_id),
          publication_decision_reference: catalog.fetch(:publication_reference),
          unit_price_amount: 24_000,
          menu_revision: 0,
          evidence_fingerprint: "a" * 64
        },
        quote_at: Time.parse(now),
        quantity: 1
      )}
      UPDATE public.order_items
         SET confirmed_at = '#{now}'::timestamptz, updated_at = '#{now}'::timestamptz
       WHERE id = '#{item_id}'::uuid;
      INSERT INTO public.payments (
        id, order_id, target_amount, currency_code, created_at, updated_at
      ) VALUES (
        '#{payment_id}', '#{order_id}', 24000, 'VND',
        '#{now}'::timestamptz, '#{now}'::timestamptz
      );
      INSERT INTO public.orders (
        id, branch_id, created_by_actor_id, order_number, channel, status,
        total_amount, currency_code, creation_idempotency_key,
        confirmation_idempotency_key, confirmed_at, payment_expires_at,
        creation_request_fingerprint, confirmation_request_fingerprint,
        commercial_schema_version,
        lock_version, created_at, updated_at
      ) VALUES (
        '#{unpaid_order_id}', '#{references.fetch(:branch_id)}', '#{actor_id}',
        'AF-PREP-UNPAID', 'takeaway', 'confirmed', 24000, 'VND',
        'prep-unpaid-#{unpaid_order_id}', 'prep-unpaid-confirm-#{unpaid_order_id}',
        '#{now}'::timestamptz, '#{now}'::timestamptz + interval '5 minutes',
        repeat('3', 64), repeat('4', 64), 2, 0,
        '#{now}'::timestamptz, '#{now}'::timestamptz
      );
      #{owner_item_insert_sql(
        id: unpaid_item_id,
        order_id: unpaid_order_id,
        terms: {
          category_id: catalog.fetch(:category_id),
          product_id: catalog.fetch(:product_id),
          variant_id: catalog.fetch(:variant_id),
          price_version_id: catalog.fetch(:published_price_id),
          publication_decision_reference: catalog.fetch(:publication_reference),
          unit_price_amount: 24_000,
          menu_revision: 0,
          evidence_fingerprint: "b" * 64
        },
        quote_at: Time.parse(now),
        quantity: 1
      )}
      UPDATE public.order_items
         SET confirmed_at = '#{now}'::timestamptz, updated_at = '#{now}'::timestamptz
       WHERE id = '#{unpaid_item_id}'::uuid;
      INSERT INTO public.payments (
        id, order_id, target_amount, currency_code, created_at, updated_at
      ) VALUES (
        '#{unpaid_payment_id}', '#{unpaid_order_id}', 24000, 'VND',
        '#{now}'::timestamptz, '#{now}'::timestamptz
      );
      INSERT INTO public.orders (
        id, branch_id, created_by_actor_id, order_number, channel, status,
        total_amount, currency_code, creation_idempotency_key,
        confirmation_idempotency_key, confirmed_at, payment_expires_at,
        creation_request_fingerprint, confirmation_request_fingerprint,
        commercial_schema_version,
        lock_version, created_at, updated_at
      ) VALUES
      (
        '#{concurrent_order_id}', '#{references.fetch(:branch_id)}', '#{actor_id}',
        'AF-PREP-CONCURRENT', 'takeaway', 'confirmed', 24000, 'VND',
        'prep-concurrent-#{concurrent_order_id}', 'prep-concurrent-confirm-#{concurrent_order_id}',
        '#{now}'::timestamptz, '#{now}'::timestamptz + interval '5 minutes',
        repeat('5', 64), repeat('6', 64), 2, 0,
        '#{now}'::timestamptz, '#{now}'::timestamptz
      ),
      (
        '#{late_order_id}', '#{references.fetch(:branch_id)}', '#{actor_id}',
        'AF-PREP-LATE', 'takeaway', 'confirmed', 24000, 'VND',
        'prep-late-#{late_order_id}', 'prep-late-confirm-#{late_order_id}',
        '#{now}'::timestamptz - interval '10 minutes',
        '#{now}'::timestamptz - interval '5 minutes',
        repeat('7', 64), repeat('8', 64), 2, 0,
        '#{now}'::timestamptz, '#{now}'::timestamptz
      );
      #{owner_item_insert_sql(
        id: concurrent_item_id,
        order_id: concurrent_order_id,
        terms: {
          category_id: catalog.fetch(:category_id),
          product_id: catalog.fetch(:product_id),
          variant_id: catalog.fetch(:variant_id),
          price_version_id: catalog.fetch(:published_price_id),
          publication_decision_reference: catalog.fetch(:publication_reference),
          unit_price_amount: 24_000,
          menu_revision: 0,
          evidence_fingerprint: "c" * 64
        },
        quote_at: Time.parse(now),
        quantity: 1
      )}
      #{owner_item_insert_sql(
        id: late_item_id,
        order_id: late_order_id,
        terms: {
          category_id: catalog.fetch(:category_id),
          product_id: catalog.fetch(:product_id),
          variant_id: catalog.fetch(:variant_id),
          price_version_id: catalog.fetch(:published_price_id),
          publication_decision_reference: catalog.fetch(:publication_reference),
          unit_price_amount: 24_000,
          menu_revision: 0,
          evidence_fingerprint: "d" * 64
        },
        quote_at: Time.parse(now),
        quantity: 1
      )}
      UPDATE public.order_items
         SET confirmed_at = '#{now}'::timestamptz, updated_at = '#{now}'::timestamptz
       WHERE id IN ('#{concurrent_item_id}'::uuid, '#{late_item_id}'::uuid);
      INSERT INTO public.payments (
        id, order_id, target_amount, currency_code, created_at, updated_at
      ) VALUES
      (
        '#{concurrent_payment_id}', '#{concurrent_order_id}', 24000, 'VND',
        '#{now}'::timestamptz, '#{now}'::timestamptz
      ),
      (
        '#{late_payment_id}', '#{late_order_id}', 24000, 'VND',
        '#{now}'::timestamptz, '#{now}'::timestamptz
      );
      INSERT INTO public.preparation_dispatches (
        id, order_id, payment_id, branch_id, status, idempotency_key,
        requested_at, lock_version, created_at, updated_at
      ) VALUES (
        '#{dispatch_id}', '#{order_id}', '#{payment_id}',
        '#{references.fetch(:branch_id)}', 'pending', 'prep-security-#{payment_id}',
        '#{now}'::timestamptz, 0, '#{now}'::timestamptz, '#{now}'::timestamptz
      );
      INSERT INTO public.outbox_events (
        id, event_key, event_type, aggregate_type, aggregate_id, payload,
        status, delivery_attempts, occurred_at, available_at, created_at, updated_at
      ) VALUES (
        '#{outbox_event_id}', 'preparation.dispatch_requested:#{dispatch_id}',
        'preparation.dispatch_requested', 'PreparationDispatch', '#{dispatch_id}',
        jsonb_build_object(
          'order_id', '#{order_id}', 'payment_id', '#{payment_id}',
          'branch_id', '#{references.fetch(:branch_id)}'
        ),
        'pending', 0, '#{now}'::timestamptz, '#{now}'::timestamptz,
        '#{now}'::timestamptz, '#{now}'::timestamptz
      );
    SQL
    {
      order_id:, item_id:, payment_id:, dispatch_id:, outbox_event_id:,
      unpaid_order_id:, unpaid_item_id:, unpaid_payment_id:,
      concurrent_order_id:, concurrent_item_id:, concurrent_payment_id:,
      late_order_id:, late_item_id:, late_payment_id:,
      branch_id: references.fetch(:branch_id)
    }
  end

  def exercise_authorized_runtime_settlement_handoff(
    database, username, password, authorization:, organization_id:, preparation:
  )
    original_configuration = ActiveRecord::Base.connection_db_config.configuration_hash
    ActiveRecord::Base.establish_connection(database.rails_configuration(username:, password:))

    settlement_authorization = Payments::Application::Contracts::SettlementAuthorization.__send__(
      :issue,
      actor_id: authorization.fetch(:actor_id),
      organization_id: organization_id,
      branch_id: preparation.fetch(:branch_id),
      session_id: authorization.fetch(:session_id),
      correlation_id: authorization.fetch(:correlation_id),
      capability: "pos.payments.cash.confirm",
      authority_kind: :owner,
      role_assignment_reference: authorization.fetch(:role_assignment_id),
      employee_reference: nil,
      assurance_reference: authorization.fetch(:payment_assurance_id),
      authorized_at: Time.current
    )
    cash_authorization = CashManagement::Application::Contracts::CommandAuthorization.__send__(
      :issue,
      operation: :open,
      actor_id: authorization.fetch(:actor_id),
      organization_id: organization_id,
      branch_id: preparation.fetch(:branch_id),
      session_id: authorization.fetch(:session_id),
      correlation_id: authorization.fetch(:correlation_id),
      capability: "pos.cash.sessions.open",
      authority_kind: :owner,
      role_assignment_reference: authorization.fetch(:role_assignment_id),
      employee_reference: nil,
      assurance_reference: authorization.fetch(:payment_assurance_id),
      authorized_at: Time.current
    )
    CashManagementComposition.service.open(
      authorization: cash_authorization,
      opening_amount: 2_000_000,
      reason: nil,
      idempotency_key: "runtime-security-cash-open"
    )
    expect do
      PaymentComposition.confirm_cash(
        order_id: preparation.fetch(:unpaid_order_id),
        actor_id: authorization.fetch(:actor_id),
        amount: 23_000,
        currency_code: "VND",
        idempotency_key: "actual-runtime-amount-mismatch",
        authorization: settlement_authorization,
        session_secret: authorization.fetch(:session_secret),
        clock: -> { Time.current }
      )
    end.to raise_error(DomainError) do |error|
      expect(error.code).to eq("payment_amount_invalid")
    end
    expect(
      Preparation::Infrastructure::Persistence::DispatchRecord
        .where(order_id: preparation.fetch(:unpaid_order_id)).count
    ).to eq(0)

    expect_missing_payment_audit_to_rollback(
      authorization:, organization_id:, preparation:
    )
    exercise_concurrent_runtime_settlement_handoff(
      authorization:, preparation:, settlement_authorization:
    )
    exercise_late_runtime_settlement(
      authorization:, preparation:, settlement_authorization:
    )

    result = PaymentComposition.confirm_cash(
      order_id: preparation.fetch(:unpaid_order_id),
      actor_id: authorization.fetch(:actor_id),
      amount: 24_000,
      currency_code: "VND",
      idempotency_key: "actual-runtime-settlement-handoff",
      authorization: settlement_authorization,
      session_secret: authorization.fetch(:session_secret),
      clock: -> { Time.current }
    )

    expect(result.replayed).to be(false)
    expect(result.payment).to have_attributes(
      funding_status: "fully_paid",
      successful_amount: 24_000
    )
    expect(result.preparation_dispatch).to have_attributes(
      order_id: preparation.fetch(:unpaid_order_id),
      payment_id: preparation.fetch(:unpaid_payment_id),
      branch_id: preparation.fetch(:branch_id),
      status: "pending"
    )
    expect(
      Preparation::Infrastructure::Persistence::DispatchRecord
        .where(order_id: preparation.fetch(:unpaid_order_id)).count
    ).to eq(1)
    expect(
      OutboxEvent.where(
        event_type: "preparation.dispatch_requested",
        aggregate_id: result.preparation_dispatch.id
      ).count
    ).to eq(1)

    replay = PaymentComposition.confirm_cash(
      order_id: preparation.fetch(:unpaid_order_id),
      actor_id: authorization.fetch(:actor_id),
      amount: 24_000,
      currency_code: "VND",
      idempotency_key: "actual-runtime-settlement-handoff",
      authorization: settlement_authorization,
      session_secret: authorization.fetch(:session_secret),
      clock: -> { Time.current }
    )
    expect(replay.replayed).to be(true)
    expect do
      PaymentComposition.confirm_cash(
        order_id: preparation.fetch(:unpaid_order_id),
        actor_id: authorization.fetch(:actor_id),
        amount: 24_000,
        currency_code: "VND",
        idempotency_key: "actual-runtime-already-settled",
        authorization: settlement_authorization,
        session_secret: authorization.fetch(:session_secret),
        clock: -> { Time.current }
      )
    end.to raise_error(DomainError) do |error|
      expect(error.code).to eq("payment_already_fully_settled")
    end
  ensure
    ActiveRecord::Base.establish_connection(original_configuration) if original_configuration
  end

  def exercise_authorized_runtime_refund(
    database, username, password, authorization:, organization_id:, preparation:
  )
    original_configuration = ActiveRecord::Base.connection_db_config.configuration_hash
    ActiveRecord::Base.establish_connection(database.rails_configuration(username:, password:))
    now = Time.current
    request_authorization = financial_authorization(
      authorization,
      organization_id: organization_id,
      branch_id: preparation.fetch(:branch_id),
      capability: "pos.payments.refund.request",
      assurance_id: authorization.fetch(:refund_request_assurance_id)
    )
    requested = PaymentComposition.request_refund(
      order_id: preparation.fetch(:unpaid_order_id),
      amount: 4_000,
      idempotency_key: "provisioned-refund-request-001",
      authorization: request_authorization,
      session_secret: authorization.fetch(:session_secret),
      clock: -> { now }
    )
    expect(requested.refund).to have_attributes(
      status: "requested",
      refund_method: "cash_manual",
      amount: 4_000
    )

    approval_actor = authorization.fetch(:second_owner)
    approval_authorization = financial_authorization(
      approval_actor,
      organization_id: organization_id,
      branch_id: preparation.fetch(:branch_id),
      capability: "pos.payments.refund.approve",
      assurance_id: approval_actor.fetch(:refund_approve_assurance_id)
    )
    approved = PaymentComposition.approve_refund(
      refund_id: requested.refund.id,
      order_id: preparation.fetch(:unpaid_order_id),
      idempotency_key: "provisioned-refund-approval-001",
      authorization: approval_authorization,
      session_secret: approval_actor.fetch(:session_secret),
      clock: -> { now }
    )
    expect(approved.refund.status).to eq("approved")

    execution_authorization = financial_authorization(
      authorization,
      organization_id: organization_id,
      branch_id: preparation.fetch(:branch_id),
      capability: "pos.payments.refund.execute",
      assurance_id: authorization.fetch(:refund_execute_assurance_id)
    )
    failed = PaymentComposition.execute_refund(
      refund_id: requested.refund.id,
      order_id: preparation.fetch(:unpaid_order_id),
      idempotency_key: "provisioned-refund-failure-001",
      authorization: execution_authorization,
      session_secret: authorization.fetch(:session_secret),
      failure_reason: "manual_payout_interrupted",
      clock: -> { now }
    )
    expect(failed.refund.status).to eq("failed")
    succeeded = PaymentComposition.execute_refund(
      refund_id: requested.refund.id,
      order_id: preparation.fetch(:unpaid_order_id),
      idempotency_key: "provisioned-refund-execution-001",
      authorization: execution_authorization,
      session_secret: authorization.fetch(:session_secret),
      evidence_digest: Digest::SHA256.hexdigest("provisioned cash refund receipt"),
      clock: -> { now }
    )
    expect(succeeded.refund.status).to eq("succeeded")
    expect(
      Payments::Infrastructure::Persistence::PaymentRecord.find(
        preparation.fetch(:unpaid_payment_id)
      )
    ).to have_attributes(funding_status: "partially_refunded", refunded_amount: 4_000)
    expect(
      Preparation::Infrastructure::Persistence::DispatchRecord
        .where(order_id: preparation.fetch(:unpaid_order_id)).count
    ).to eq(1)
    ready = Queue.new
    release = Queue.new
    outcomes = Queue.new
    threads = 2.times.map do |index|
      Thread.new do
        ActiveRecord::Base.connection_pool.with_connection do
          ready << true
          release.pop
          begin
            concurrent = PaymentComposition.request_refund(
              order_id: preparation.fetch(:unpaid_order_id),
              amount: 20_000,
              idempotency_key: "concurrent-refund-request-00#{index}",
              authorization: request_authorization,
              session_secret: authorization.fetch(:session_secret),
              clock: -> { Time.current }
            )
            outcomes << [ :created, concurrent.refund.id ]
          rescue Payments::Domain::Errors::RuleViolation => error
            outcomes << [ :rejected, error.code ]
          end
        end
      end
    end
    2.times { ready.pop }
    2.times { release << true }
    threads.each(&:join)
    concurrent_outcomes = 2.times.map { outcomes.pop }
    expect(concurrent_outcomes.count { |kind, _| kind == :created }).to eq(1)
    expect(concurrent_outcomes.count { |kind, code|
      kind == :rejected && code == "refundable_amount_exceeded"
    }).to eq(1)
  ensure
    ActiveRecord::Base.establish_connection(original_configuration) if original_configuration
  end

  def install_bank_reconciliation_security_fixture(database, references:, actor_id:, catalog:)
    order_id = SecureRandom.uuid
    item_id = SecureRandom.uuid
    payment_id = SecureRandom.uuid
    now = Time.now.utc.iso8601(6)
    database.execute(<<~SQL)
      INSERT INTO public.orders (
        id, branch_id, created_by_actor_id, order_number, channel, status,
        total_amount, currency_code, creation_idempotency_key,
        confirmation_idempotency_key, confirmed_at, payment_expires_at,
        creation_request_fingerprint, confirmation_request_fingerprint,
        commercial_schema_version, lock_version, created_at, updated_at
      ) VALUES (
        '#{order_id}', '#{references.fetch(:branch_id)}', '#{actor_id}',
        'AF-POS2F-BANK', 'takeaway', 'confirmed', 24000, 'VND',
        'pos2f-bank-create-#{order_id}', 'pos2f-bank-confirm-#{order_id}',
        '#{now}'::timestamptz, '#{now}'::timestamptz + interval '5 minutes',
        repeat('9', 64), repeat('8', 64), 2, 0,
        '#{now}'::timestamptz, '#{now}'::timestamptz
      );
      #{owner_item_insert_sql(
        id: item_id,
        order_id: order_id,
        terms: {
          category_id: catalog.fetch(:category_id),
          product_id: catalog.fetch(:product_id),
          variant_id: catalog.fetch(:variant_id),
          price_version_id: catalog.fetch(:published_price_id),
          publication_decision_reference: catalog.fetch(:publication_reference),
          unit_price_amount: 24_000,
          menu_revision: 0,
          evidence_fingerprint: "9" * 64
        },
        quote_at: Time.parse(now),
        quantity: 1
      )}
      UPDATE public.order_items
         SET confirmed_at = '#{now}'::timestamptz, updated_at = '#{now}'::timestamptz
       WHERE id = '#{item_id}'::uuid;
      INSERT INTO public.payments (
        id, order_id, target_amount, currency_code, created_at, updated_at
      ) VALUES (
        '#{payment_id}', '#{order_id}', 24000, 'VND',
        '#{now}'::timestamptz, '#{now}'::timestamptz
      );
    SQL
    {
      order_id: order_id,
      payment_id: payment_id,
      branch_id: references.fetch(:branch_id)
    }
  end

  def exercise_authorized_runtime_payment_activity(
    database, username, password, authorization:, organization_id:, preparation:
  )
    original_configuration = ActiveRecord::Base.connection_db_config.configuration_hash
    ActiveRecord::Base.establish_connection(database.rails_configuration(username:, password:))
    review_authorization = financial_authorization(
      authorization,
      organization_id: organization_id,
      branch_id: preparation.fetch(:branch_id),
      capability: "pos.payments.review.read",
      assurance_id: authorization.fetch(:payment_review_assurance_id)
    )
    page = PaymentComposition.list_activity(
      order_id: preparation.fetch(:unpaid_order_id),
      page_request: Payments::Application::Contracts::PaymentActivityPageRequest.new(
        cursor: nil,
        limit: 100
      ),
      authorization: review_authorization,
      session_secret: authorization.fetch(:session_secret)
    )

    expect(page.activities.map(&:activity_type)).to include(
      "payment_attempt",
      "payment_refund_requested",
      "payment_refund_approval",
      "payment_refund_execution"
    )
    expect(page.activities.map(&:failure_code)).to include("manual_payout_interrupted")
  ensure
    ActiveRecord::Base.establish_connection(original_configuration) if original_configuration
  end

  def exercise_authorized_runtime_bank_reconciliation(
    database, username, password, authorization:, organization_id:, bank:
  )
    configuration_key = Payments::Infrastructure::Adapters::
      EnvironmentBankTransferBeneficiaryConfiguration::ENVIRONMENT_KEY
    original_configuration_value = ENV[configuration_key]
    ENV[configuration_key] = {
      bank.fetch(:branch_id) => {
        bank_name: "Disposable Security Test Bank",
        account_holder: "DISPOSABLE SECURITY BENEFICIARY",
        account_number: "000011112222"
      }
    }.to_json
    original_configuration = ActiveRecord::Base.connection_db_config.configuration_hash
    ActiveRecord::Base.establish_connection(database.rails_configuration(username:, password:))
    observed_at = Time.current
    observation_authorization = financial_authorization(
      authorization,
      organization_id: organization_id,
      branch_id: bank.fetch(:branch_id),
      capability: "pos.payments.bank.observe",
      assurance_id: authorization.fetch(:bank_observe_assurance_id)
    )
    evidence_result = PaymentComposition.record_reconciliation_evidence(
      source_type: "bank_observation",
      order_id: bank.fetch(:order_id),
      amount: 24_000,
      currency_code: "VND",
      external_reference: "provisioned-runtime-bank-reference",
      evidence_digest: Digest::SHA256.hexdigest("provisioned bank observation"),
      observed_at: observed_at,
      idempotency_key: "provisioned-bank-observation-001",
      authorization: observation_authorization,
      session_secret: authorization.fetch(:session_secret),
      clock: -> { observed_at }
    )
    expect(evidence_result.reconciliation_case).to have_attributes(
      classification: "exact",
      status: "open"
    )
    expect(
      Preparation::Infrastructure::Persistence::DispatchRecord
        .where(order_id: bank.fetch(:order_id)).count
    ).to eq(0)

    reviewer = authorization.fetch(:second_owner)
    approval_authorization = financial_authorization(
      reviewer,
      organization_id: organization_id,
      branch_id: bank.fetch(:branch_id),
      capability: "pos.payments.reconciliation.approve",
      assurance_id: reviewer.fetch(:reconciliation_approve_assurance_id)
    )
    rejection = PaymentComposition.decide_reconciliation(
      decision: "rejected",
      reason_code: "operator_review_completed",
      case_id: evidence_result.reconciliation_case.id,
      order_id: bank.fetch(:order_id),
      idempotency_key: "provisioned-bank-rejection-001",
      authorization: approval_authorization,
      session_secret: reviewer.fetch(:session_secret),
      clock: -> { observed_at }
    )
    expect(rejection.reconciliation_case.status).to eq("rejected")
    reopening = PaymentComposition.decide_reconciliation(
      decision: "reopened",
      reason_code: "review_correction",
      case_id: evidence_result.reconciliation_case.id,
      order_id: bank.fetch(:order_id),
      idempotency_key: "provisioned-bank-reopening-001",
      authorization: approval_authorization,
      session_secret: reviewer.fetch(:session_secret),
      clock: -> { observed_at }
    )
    expect(reopening.reconciliation_case.status).to eq("open")
    approval = PaymentComposition.approve_reconciliation(
      case_id: evidence_result.reconciliation_case.id,
      order_id: bank.fetch(:order_id),
      idempotency_key: "provisioned-bank-approval-001",
      authorization: approval_authorization,
      session_secret: reviewer.fetch(:session_secret),
      clock: -> { observed_at }
    )
    expect(approval.settlement.payment).to have_attributes(
      funding_status: "fully_paid",
      successful_amount: 24_000
    )
    expect(approval.settlement.payment_attempt).to have_attributes(
      method: "bank_transfer",
      status: "succeeded"
    )
    expect(
      Preparation::Infrastructure::Persistence::DispatchRecord
        .where(order_id: bank.fetch(:order_id)).count
    ).to eq(1)
  ensure
    if original_configuration_value.nil?
      ENV.delete(configuration_key)
    else
      ENV[configuration_key] = original_configuration_value
    end
    ActiveRecord::Base.establish_connection(original_configuration) if original_configuration
  end

  def financial_authorization(
    authorization, organization_id:, branch_id:, capability:, assurance_id:
  )
    Payments::Application::Contracts::FinancialOperationAuthorization.__send__(
      :issue,
      actor_id: authorization.fetch(:actor_id),
      organization_id: organization_id,
      branch_id: branch_id,
      session_id: authorization.fetch(:session_id),
      correlation_id: authorization.fetch(:correlation_id),
      capability: capability,
      authority_kind: :owner,
      role_assignment_reference: authorization.fetch(:role_assignment_id),
      employee_reference: nil,
      assurance_reference: assurance_id,
      authorized_at: Time.current
    )
  end

  def exercise_concurrent_runtime_settlement_handoff(
    authorization:, preparation:, settlement_authorization:
  )
    ready = Queue.new
    release = Queue.new
    backend_pids = Queue.new
    outcomes = Queue.new
    threads = 2.times.map do
      Thread.new do
        ActiveRecord::Base.connection_pool.with_connection do
          backend_pids << ActiveRecord::Base.connection.select_value("SELECT pg_backend_pid()")
          ready << true
          release.pop
          outcomes << PaymentComposition.confirm_cash(
            order_id: preparation.fetch(:concurrent_order_id),
            actor_id: authorization.fetch(:actor_id),
            amount: 24_000,
            currency_code: "VND",
            idempotency_key: "actual-runtime-concurrent-settlement",
            authorization: settlement_authorization,
            session_secret: authorization.fetch(:session_secret),
            clock: -> { Time.current }
          )
        end
      rescue StandardError => error
        outcomes << error
      end
    end
    2.times { ready.pop }
    2.times { release << true }
    threads.each do |thread|
      raise "concurrent settlement worker did not finish" unless thread.join(10)
    end
    expect(2.times.map { backend_pids.pop }.uniq.length).to eq(2)
    results = 2.times.map { outcomes.pop }

    expect(results.grep(StandardError)).to be_empty
    expect(results.map(&:replayed)).to contain_exactly(false, true)
    expect(
      Preparation::Infrastructure::Persistence::DispatchRecord
        .where(order_id: preparation.fetch(:concurrent_order_id)).count
    ).to eq(1)
    dispatch = Preparation::Infrastructure::Persistence::DispatchRecord.find_by!(
      order_id: preparation.fetch(:concurrent_order_id)
    )
    expect(
      OutboxEvent.where(
        event_type: "preparation.dispatch_requested",
        aggregate_id: dispatch.id
      ).count
    ).to eq(1)
  ensure
    threads&.each { |thread| thread.join(1) }
  end

  def exercise_late_runtime_settlement(authorization:, preparation:, settlement_authorization:)
    result = PaymentComposition.confirm_cash(
      order_id: preparation.fetch(:late_order_id),
      actor_id: authorization.fetch(:actor_id),
      amount: 24_000,
      currency_code: "VND",
      idempotency_key: "actual-runtime-late-settlement",
      authorization: settlement_authorization,
      session_secret: authorization.fetch(:session_secret),
      clock: -> { Time.current }
    )

    expect(result.replayed).to be(false)
    expect(result.payment).to have_attributes(funding_status: "fully_paid", successful_amount: 24_000)
    expect(result.preparation_dispatch).to be_nil
    expect(result.review_case).to have_attributes(
      order_id: preparation.fetch(:late_order_id),
      payment_id: preparation.fetch(:late_payment_id),
      status: "open"
    )
    expect(
      Preparation::Infrastructure::Persistence::DispatchRecord
        .where(order_id: preparation.fetch(:late_order_id)).count
    ).to eq(0)
    expect(
      OutboxEvent.where("payload ->> 'order_id' = ?", preparation.fetch(:late_order_id)).count
    ).to eq(0)
  end

  def exercise_workforce_assignment_fencing(
    database, username, password, authorization:, organization_id:, preparation:
  )
    with_runtime_login(database, username, password) do |runtime|
      runtime.exec("BEGIN")
      runtime.exec_params(
        <<~SQL,
          SELECT * FROM public.payment_open_settlement_transition(
            $1::varchar, $2::uuid, $3::uuid, 24000, 'VND',
            'staff-workforce-fencing', $4::uuid, $5::uuid, $6::uuid, $7::uuid,
            $8::uuid, 'pos.payments.cash.confirm', 'staff', $9::uuid, $10::uuid,
            NULL::uuid, $11::uuid, clock_timestamp(), 'cash'::varchar, NULL::uuid
          )
        SQL
        [
          authorization.fetch(:session_secret), preparation.fetch(:unpaid_order_id),
          preparation.fetch(:unpaid_payment_id), SecureRandom.uuid,
          authorization.fetch(:actor_id), organization_id, preparation.fetch(:branch_id),
          authorization.fetch(:session_id), authorization.fetch(:role_assignment_id),
          authorization.fetch(:employee_id), authorization.fetch(:correlation_id)
        ]
      )

      database.with_sql_connection do |revoker|
        revoker.exec("BEGIN")
        revoker.exec("SET LOCAL lock_timeout = '200ms'")
        expect do
          revoker.exec_params(
            <<~SQL,
              UPDATE public.employee_branch_assignments
                 SET terminated_at = now(), termination_approval_reference = $2::uuid,
                     ended_by_actor_reference = $3::uuid, updated_at = now()
               WHERE id = $1::uuid
            SQL
            [
              authorization.fetch(:branch_assignment_id), SecureRandom.uuid,
              authorization.fetch(:actor_id)
            ]
          )
        end.to raise_error(PG::Error) do |error|
          expect(error.result.error_field(PG::Result::PG_DIAG_SQLSTATE)).to eq("55P03")
        end
      ensure
        revoker.exec("ROLLBACK") if revoker.transaction_status != PG::PQTRANS_IDLE
      end
    ensure
      runtime.exec("ROLLBACK") if runtime.transaction_status != PG::PQTRANS_IDLE
    end
    expect(database.query_value(<<~SQL)).to eq("0")
      SELECT count(*) FROM public.employee_branch_assignments
       WHERE id = '#{authorization.fetch(:branch_assignment_id)}'::uuid
         AND terminated_at IS NOT NULL
    SQL
  end

  def expect_missing_payment_audit_to_rollback(authorization:, organization_id:, preparation:)
    null_audit_log = Object.new
    null_audit_log.define_singleton_method(:payment_confirmed) { |**| nil }
    null_audit_log.define_singleton_method(:amount_mismatch) { |**| nil }
    settlement_authorization = Payments::Application::Contracts::SettlementAuthorization.__send__(
      :issue,
      actor_id: authorization.fetch(:actor_id),
      organization_id: organization_id,
      branch_id: preparation.fetch(:branch_id),
      session_id: authorization.fetch(:session_id),
      correlation_id: authorization.fetch(:correlation_id),
      capability: "pos.payments.cash.confirm",
      authority_kind: :owner,
      role_assignment_reference: authorization.fetch(:role_assignment_id),
      employee_reference: nil,
      assurance_reference: authorization.fetch(:payment_assurance_id),
      authorized_at: Time.current
    )
    expect do
      Payments::Application::UseCases::ConfirmSettlement.new(
        order_gateway: Orders::Infrastructure::Adapters::ActiveRecordOrderSettlementGateway.new,
        payment_repository: Payments::Infrastructure::Persistence::ActiveRecordPaymentRepository.new,
        preparation_gateway: PreparationComposition.settlement_dispatch_gateway,
        review_case_gateway: Payments::Infrastructure::Adapters::ActiveRecordReviewCaseGateway.new,
        audit_log: null_audit_log,
        unit_of_work: PaymentTransactionAdapter.new,
        settlement_transition_boundary:
          Payments::Infrastructure::Persistence::PostgresqlSettlementTransitionBoundary.new,
        id_generator: -> { SecureRandom.uuid },
        clock: -> { Time.current }
      ).call(
        method: "cash",
        order_id: preparation.fetch(:unpaid_order_id),
        actor_id: authorization.fetch(:actor_id),
        amount: 24_000,
        currency_code: "VND",
        idempotency_key: "missing-audit-rollback",
        authorization: settlement_authorization,
        session_secret: authorization.fetch(:session_secret)
      )
    end.to raise_error(
      Payments::Application::Ports::SettlementTransitionBoundary::RuntimeSecurityControlFailure
    )
    expect(
      Payments::Infrastructure::Persistence::PaymentAttemptRecord
        .where(idempotency_key: "missing-audit-rollback").count
    ).to eq(0)
    expect(
      Preparation::Infrastructure::Persistence::DispatchRecord
        .where(order_id: preparation.fetch(:unpaid_order_id)).count
    ).to eq(0)
    expect(
      OutboxEvent.where(
        "payload ->> 'order_id' = ?", preparation.fetch(:unpaid_order_id)
      ).count
    ).to eq(0)
  ensure
    if ActiveRecord::Base.connected?
      expect(
        Payments::Infrastructure::Persistence::PaymentRecord
          .find(preparation.fetch(:unpaid_payment_id)).funding_status
      ).to eq("unpaid")
    end
  end

  def exercise_authorized_preparation_worker_intake(database, username, password, preparation:)
    original_configuration = ActiveRecord::Base.connection_db_config.configuration_hash
    ActiveRecord::Base.establish_connection(database.rails_configuration(username:, password:))
    at = Time.now.utc

    work = PreparationComposition.schedule_dispatch_intake_use_case(clock: -> { at })
      .call(limit: 100)
      .find { |candidate| candidate.outbox_event_id == preparation.fetch(:outbox_event_id) }
    expect(work).not_to be_nil
    result = PreparationComposition.accept_dispatch(
      outbox_event_id: work.outbox_event_id,
      attempt_id: work.attempt_id,
      lease_token: work.lease_token,
      clock: -> { at }
    )
    expect(result).not_to be_replayed
    expect(result.ticket).to have_attributes(
      dispatch_id: preparation.fetch(:dispatch_id),
      order_id: preparation.fetch(:order_id)
    )
  ensure
    ActiveRecord::Base.establish_connection(original_configuration) if original_configuration
  end

  def exercise_existing_ticket_confirmation_evidence(database, username, password, preparation:)
    database.execute(<<~SQL)
      DELETE FROM public.preparation_transition_contexts
       WHERE outbox_event_id = '#{preparation.fetch(:outbox_event_id)}'::uuid;
      ALTER TABLE public.preparation_dispatch_attempts
        DISABLE TRIGGER preparation_dispatch_attempts_protect_evidence;
      DELETE FROM public.preparation_dispatch_attempts
       WHERE outbox_event_id = '#{preparation.fetch(:outbox_event_id)}'::uuid;
      ALTER TABLE public.preparation_dispatch_attempts
        ENABLE TRIGGER preparation_dispatch_attempts_protect_evidence;
      ALTER TABLE public.outbox_events
        DISABLE TRIGGER preparation_outbox_runtime_transition_guard;
      UPDATE public.outbox_events
         SET status = 'pending', published_at = NULL,
             available_at = clock_timestamp() - interval '1 second', updated_at = now()
       WHERE id = '#{preparation.fetch(:outbox_event_id)}'::uuid;
      ALTER TABLE public.outbox_events
        ENABLE TRIGGER preparation_outbox_runtime_transition_guard;
    SQL
    with_runtime_login(database, username, password) do |worker|
      lease_token = SecureRandom.uuid
      attempt_id = worker.exec_params(
        "SELECT public.preparation_claim_dispatch_delivery(" \
          "$1::uuid, $1::uuid, $2::uuid, 'preparation.dispatch_consumer') AS id",
        [ preparation.fetch(:outbox_event_id), lease_token ]
      ).first.fetch("id")
      fingerprint = database.query_value(<<~SQL)
        SELECT source_snapshot_fingerprint
          FROM public.preparation_tickets
         WHERE preparation_dispatch_id = '#{preparation.fetch(:dispatch_id)}'::uuid
      SQL
      failure_reference = SecureRandom.uuid
      failure_sql =
        "SELECT public.preparation_fail_dispatch_delivery(" \
        "$1::uuid, $2::uuid, 'evidence_integrity', " \
        "'existing_ticket_inconsistent', $3::uuid, $4::varchar)"

      expect do
        worker.exec_params(
          failure_sql,
          [ attempt_id, lease_token, failure_reference, fingerprint ]
        )
      end.to raise_error(PG::Error) do |error|
        expect(error.result.error_field(PG::Result::PG_DIAG_SQLSTATE)).to eq("42501")
      end
      database.execute(<<~SQL)
        ALTER TABLE public.preparation_items DISABLE TRIGGER USER;
        UPDATE public.preparation_items
           SET source_confirmed_at = source_confirmed_at + interval '1 second'
         WHERE source_order_item_id = '#{preparation.fetch(:item_id)}'::uuid;
        ALTER TABLE public.preparation_items ENABLE TRIGGER USER;
      SQL
      expect(
        worker.exec_params(
          failure_sql,
          [ attempt_id, lease_token, failure_reference, fingerprint ]
        ).getvalue(0, 0)
      ).to eq("t")
      evidence = database.execute(<<~SQL, [ attempt_id ]).first
        SELECT source_snapshot_fingerprint, facts
          FROM public.preparation_dispatch_failure_evidence
         WHERE dispatch_attempt_id = $1::uuid
      SQL
      expect(evidence.fetch("source_snapshot_fingerprint")).to eq(fingerprint)
      expect(JSON.parse(evidence.fetch("facts")).fetch("ticket")).to include(
        "ticket_source_snapshot_fingerprint" => fingerprint,
        "ticket_item_count" => 1
      )
      quarantine_id = worker.exec_params(
        "SELECT public.preparation_quarantine_dispatch_event($1::uuid) AS id",
        [ preparation.fetch(:outbox_event_id) ]
      ).first.fetch("id")
      quarantine = database.execute(<<~SQL, [ quarantine_id ]).first
        SELECT reason_code, failure_reference::text
          FROM public.preparation_dispatch_quarantines
         WHERE id = $1::uuid
      SQL
      expect(quarantine).to include(
        "reason_code" => "existing_ticket_inconsistent",
        "failure_reference" => failure_reference
      )
    end
  end

  def exercise_hostile_worker_recovery_boundary(database, username, password, order_id:)
    backoff_seconds = Preparation::Application::DispatchRecoveryPolicy::RETRY_BACKOFF
    malformed_event_id = SecureRandom.uuid
    missing_dispatch_event_id = SecureRandom.uuid
    unsupported_order_id = SecureRandom.uuid
    unsupported_payment_id = SecureRandom.uuid
    unsupported_dispatch_id = SecureRandom.uuid
    unsupported_event_id = SecureRandom.uuid
    database.execute(<<~SQL)
      INSERT INTO public.outbox_events (
        id, event_key, event_type, aggregate_type, aggregate_id, payload,
        status, delivery_attempts, occurred_at, available_at, created_at, updated_at
      ) VALUES
      (
        '#{malformed_event_id}', 'preparation.dispatch_requested:#{malformed_event_id}',
        'preparation.dispatch_requested', 'FabricatedAggregate', '#{SecureRandom.uuid}',
        '{}'::jsonb, 'pending', 0, now(), now(), now(), now()
      ),
      (
        '#{missing_dispatch_event_id}',
        'preparation.dispatch_requested:#{missing_dispatch_event_id}',
        'preparation.dispatch_requested', 'PreparationDispatch', '#{SecureRandom.uuid}',
        '{}'::jsonb, 'pending', 0, now(), now(), now(), now()
      );
      INSERT INTO public.orders (
        id, branch_id, created_by_actor_id, order_number, channel, status,
        total_amount, currency_code, creation_idempotency_key,
        confirmation_idempotency_key, confirmed_at, payment_expires_at,
        creation_request_fingerprint, confirmation_request_fingerprint,
        commercial_schema_version, lock_version, created_at, updated_at
      )
      SELECT '#{unsupported_order_id}'::uuid, branch_id, created_by_actor_id,
             'AF-PREP-UNSUPPORTED', channel, 'confirmed', total_amount, currency_code,
             'prep-unsupported-#{unsupported_order_id}',
             'prep-unsupported-confirm-#{unsupported_order_id}',
             now(), now() + interval '5 minutes', repeat('e', 64), repeat('f', 64),
             1, 0, now(), now()
        FROM public.orders WHERE id = '#{order_id}'::uuid;
      INSERT INTO public.payments (
        id, order_id, target_amount, currency_code, created_at, updated_at
      )
      SELECT '#{unsupported_payment_id}'::uuid, '#{unsupported_order_id}'::uuid,
             total_amount, currency_code, now(), now()
        FROM public.orders WHERE id = '#{unsupported_order_id}'::uuid;
      INSERT INTO public.preparation_dispatches (
        id, order_id, payment_id, branch_id, status, idempotency_key,
        requested_at, lock_version, created_at, updated_at
      )
      SELECT '#{unsupported_dispatch_id}'::uuid, '#{unsupported_order_id}'::uuid,
             '#{unsupported_payment_id}'::uuid, branch_id, 'pending',
             'prep-unsupported-#{unsupported_payment_id}', now(), 0, now(), now()
        FROM public.orders WHERE id = '#{unsupported_order_id}'::uuid;
      INSERT INTO public.outbox_events (
        id, event_key, event_type, aggregate_type, aggregate_id, payload,
        status, delivery_attempts, occurred_at, available_at, created_at, updated_at
      )
      SELECT '#{unsupported_event_id}'::uuid,
             'preparation.dispatch_requested:#{unsupported_dispatch_id}',
             'preparation.dispatch_requested', 'PreparationDispatch',
             '#{unsupported_dispatch_id}'::uuid,
             jsonb_build_object(
               'order_id', '#{unsupported_order_id}',
               'payment_id', '#{unsupported_payment_id}',
               'branch_id', branch_id::text
             ),
             'pending', 0, now(), now(), now(), now()
        FROM public.orders WHERE id = '#{unsupported_order_id}'::uuid;
    SQL
    with_runtime_login(database, username, password) do |worker|
      derived_quarantines = [
        [ malformed_event_id, "outbox_event_inconsistent" ],
        [ missing_dispatch_event_id, "dispatch_missing" ]
      ].map do |derived_event_id, expected_reason|
        quarantine_id = worker.exec_params(
          "SELECT public.preparation_quarantine_dispatch_event($1::uuid) AS id",
          [ derived_event_id ]
        ).first.fetch("id")
        quarantine = worker.exec_params(<<~SQL, [ quarantine_id ]).first
          SELECT reason_code, preparation_dispatch_id
            FROM public.preparation_dispatch_quarantines
           WHERE id = $1::uuid
        SQL
        expect(quarantine).to include(
          "reason_code" => expected_reason,
          "preparation_dispatch_id" => nil
        )
        quarantine_id
      end
      expect(derived_quarantines.uniq.length).to eq(2)

      unsupported_token = SecureRandom.uuid
      unsupported_attempt_id = worker.exec_params(
        "SELECT public.preparation_claim_dispatch_delivery(" \
          "$1::uuid, $1::uuid, $2::uuid, 'preparation.dispatch_consumer') AS id",
        [ unsupported_event_id, unsupported_token ]
      ).first.fetch("id")
      unsupported_reference = SecureRandom.uuid
      expect(
        worker.exec_params(
          "SELECT public.preparation_fail_dispatch_delivery(" \
            "$1::uuid, $2::uuid, 'unsupported', 'order_snapshot_unsupported', " \
            "$3::uuid, NULL)",
          [ unsupported_attempt_id, unsupported_token, unsupported_reference ]
        ).getvalue(0, 0)
      ).to eq("t")
      unsupported_evidence = database.execute(<<~SQL, [ unsupported_attempt_id ]).first
        SELECT classification, error_code, facts
          FROM public.preparation_dispatch_failure_evidence
         WHERE dispatch_attempt_id = $1::uuid
      SQL
      expect(unsupported_evidence).to include(
        "classification" => "unsupported",
        "error_code" => "order_snapshot_unsupported"
      )
      expect(JSON.parse(unsupported_evidence.fetch("facts"))).to include(
        "order_commercial_schema_version" => 1,
        "order_item_count" => 0
      )
      unsupported_quarantine_id = worker.exec_params(
        "SELECT public.preparation_quarantine_dispatch_event($1::uuid) AS id",
        [ unsupported_event_id ]
      ).first.fetch("id")
      unsupported_quarantine = database.execute(<<~SQL, [ unsupported_quarantine_id ]).first
        SELECT reason_code, failure_reference::text
          FROM public.preparation_dispatch_quarantines
         WHERE id = $1::uuid
      SQL
      expect(unsupported_quarantine).to include(
        "reason_code" => "order_snapshot_unsupported",
        "failure_reference" => unsupported_reference
      )

      event_id = worker.exec_params(<<~SQL, [ order_id ]).first.fetch("id")
        SELECT events.id
          FROM public.outbox_events AS events
          JOIN public.preparation_dispatches AS dispatches
            ON dispatches.id = events.aggregate_id
         WHERE dispatches.order_id = $1::uuid
           AND events.event_type = 'preparation.dispatch_requested'
      SQL

      expect_sqlstate(
        worker,
        "SELECT public.preparation_quarantine_dispatch_event('#{event_id}'::uuid)",
        "42501"
      )
      expect_sqlstate(
        worker,
        "SELECT public.preparation_claim_dispatch_delivery(" \
          "'#{event_id}'::uuid, '#{event_id}'::uuid, '#{SecureRandom.uuid}'::uuid, " \
          "'hostile.worker', now() + interval '1 day', 32, now())",
        "42883"
      )
      expect_sqlstate(
        worker,
        "SELECT public.preparation_quarantine_dispatch_event(" \
          "'#{event_id}'::uuid, 'fabricated_reason', '#{SecureRandom.uuid}'::uuid, " \
          "'#{event_id}'::uuid, now())",
        "42883"
      )

      stale_token = SecureRandom.uuid
      stale_attempt_id = worker.exec_params(
        "SELECT public.preparation_claim_dispatch_delivery(" \
          "$1::uuid, $1::uuid, $2::uuid, 'stale.worker') AS id",
        [ event_id, stale_token ]
      ).first.fetch("id")
      expect(worker.exec_params(
        "SELECT public.preparation_claim_dispatch_delivery(" \
          "$1::uuid, $1::uuid, $2::uuid, 'competing.worker') AS id",
        [ event_id, SecureRandom.uuid ]
      ).first.fetch("id")).to be_nil
      database.execute(<<~SQL)
        ALTER TABLE public.preparation_dispatch_attempts
          DISABLE TRIGGER preparation_dispatch_attempts_protect_evidence;
        UPDATE public.preparation_dispatch_attempts
           SET started_at = clock_timestamp() - interval '3 minutes',
               heartbeat_at = clock_timestamp() - interval '3 minutes',
               lease_expires_at = clock_timestamp() - interval '1 minute'
         WHERE id = '#{stale_attempt_id}'::uuid;
        ALTER TABLE public.preparation_dispatch_attempts
          ENABLE TRIGGER preparation_dispatch_attempts_protect_evidence;
      SQL
      replacement_token = SecureRandom.uuid
      replacement_attempt_id = worker.exec_params(
        "SELECT public.preparation_claim_dispatch_delivery(" \
          "$1::uuid, $1::uuid, $2::uuid, 'replacement.worker') AS id",
        [ event_id, replacement_token ]
      ).first.fetch("id")
      expect(replacement_attempt_id).not_to be_nil
      expect_sqlstate(
        worker,
        "SELECT public.preparation_heartbeat_dispatch_delivery(" \
          "'#{stale_attempt_id}'::uuid, '#{stale_token}'::uuid)",
        "42501"
      )
      expect_sqlstate(
        worker,
        "SELECT public.preparation_succeed_dispatch_delivery(" \
          "'#{stale_attempt_id}'::uuid, '#{stale_token}'::uuid)",
        "42501"
      )
      expiry_before = database.execute(
        "SELECT lease_expires_at::text FROM public.preparation_dispatch_attempts WHERE id = $1::uuid",
        [ replacement_attempt_id ]
      ).getvalue(0, 0)
      worker.exec_params(
        "SELECT public.preparation_heartbeat_dispatch_delivery($1::uuid, $2::uuid)",
        [ replacement_attempt_id, replacement_token ]
      )
      expiry_after = database.execute(
        "SELECT lease_expires_at::text FROM public.preparation_dispatch_attempts WHERE id = $1::uuid",
        [ replacement_attempt_id ]
      ).getvalue(0, 0)
      expect(expiry_after).to eq(expiry_before)
      expect_sqlstate(
        worker,
        "SELECT public.preparation_fail_dispatch_delivery(" \
          "'#{replacement_attempt_id}'::uuid, '#{replacement_token}'::uuid, " \
          "'permanent', 'fabricated_reason', '#{SecureRandom.uuid}'::uuid, NULL)",
        "42501"
      )
      expect_sqlstate(
        worker,
        "SELECT public.preparation_fail_dispatch_delivery(" \
          "'#{replacement_attempt_id}'::uuid, '#{replacement_token}'::uuid, " \
          "'permanent', 'dispatch_missing', '#{SecureRandom.uuid}'::uuid, NULL)",
        "42501"
      )
      expect_sqlstate(
        worker,
        "SELECT public.preparation_fail_dispatch_delivery(" \
          "'#{replacement_attempt_id}'::uuid, '#{replacement_token}'::uuid, " \
          "'unsupported', 'order_snapshot_unsupported', '#{SecureRandom.uuid}'::uuid, NULL)",
        "42501"
      )
      worker.exec_params(
        "SELECT public.preparation_fail_dispatch_delivery(" \
          "$1::uuid, $2::uuid, 'transient', 'order_snapshot_unavailable', $3::uuid, NULL)",
        [ replacement_attempt_id, replacement_token, SecureRandom.uuid ]
      )
      failure_evidence = database.execute(<<~SQL, [ replacement_attempt_id ]).first
        SELECT source_snapshot_fingerprint, facts
          FROM public.preparation_dispatch_failure_evidence
         WHERE dispatch_attempt_id = $1::uuid
      SQL
      expect(failure_evidence.fetch("source_snapshot_fingerprint")).to be_nil
      expect(JSON.parse(failure_evidence.fetch("facts"))).to include(
        "event_id" => event_id,
        "dispatch_id" => be_a(String),
        "order_commercial_schema_version" => 2,
        "order_item_count" => 1,
        "attempt_number" => 2
      )
      expect_sqlstate(
        worker,
        "SELECT public.preparation_quarantine_dispatch_event('#{event_id}'::uuid)",
        "42501"
      )
      database.execute(<<~SQL)
        ALTER TABLE public.preparation_dispatch_failure_evidence
          DISABLE TRIGGER preparation_dispatch_failure_evidence_immutable;
        DELETE FROM public.preparation_dispatch_failure_evidence
         WHERE outbox_event_id = '#{event_id}'::uuid;
        ALTER TABLE public.preparation_dispatch_failure_evidence
          ENABLE TRIGGER preparation_dispatch_failure_evidence_immutable;
        ALTER TABLE public.preparation_dispatch_attempts
          DISABLE TRIGGER preparation_dispatch_attempts_protect_evidence;
        DELETE FROM public.preparation_dispatch_attempts
         WHERE outbox_event_id = '#{event_id}'::uuid;
        ALTER TABLE public.preparation_dispatch_attempts
          ENABLE TRIGGER preparation_dispatch_attempts_protect_evidence;
        UPDATE public.outbox_events
           SET available_at = clock_timestamp() - interval '1 second'
         WHERE id = '#{event_id}'::uuid;
      SQL

      tokens = []
      attempt_ids = []
      Preparation::Application::DispatchRecoveryPolicy::MAXIMUM_ATTEMPTS.times do |index|
        database.execute(
          "UPDATE public.outbox_events SET available_at = clock_timestamp() - interval '1 second' " \
            "WHERE id = $1::uuid",
          [ event_id ]
        ) unless index.zero?
        token = SecureRandom.uuid
        attempt_id = worker.exec_params(
          "SELECT public.preparation_claim_dispatch_delivery(" \
            "$1::uuid, $1::uuid, $2::uuid, 'preparation.dispatch_consumer') AS id",
          [ event_id, token ]
        ).first.fetch("id")
        expect(attempt_id).not_to be_nil
        tokens << token
        attempt_ids << attempt_id

        lease = database.execute(<<~SQL, [ attempt_id ]).first
          SELECT extract(epoch FROM (lease_expires_at - started_at)) AS duration,
                 attempt_number
            FROM public.preparation_dispatch_attempts
           WHERE id = $1::uuid
        SQL
        expect(lease.fetch("duration").to_f).to eq(
          Preparation::Application::DispatchRecoveryPolicy::LEASE_DURATION.to_f
        )
        expect(Integer(lease.fetch("attempt_number"))).to eq(index + 1)

        if index.zero?
          competing = worker.exec_params(
            "SELECT public.preparation_claim_dispatch_delivery(" \
              "$1::uuid, $1::uuid, $2::uuid, 'competing.worker') AS id",
            [ event_id, SecureRandom.uuid ]
          ).first.fetch("id")
          expect(competing).to be_nil
          expect_sqlstate(
            worker,
            "SELECT public.preparation_heartbeat_dispatch_delivery(" \
              "'#{attempt_id}'::uuid, '#{SecureRandom.uuid}'::uuid)",
            "42501"
          )
          expect_sqlstate(
            worker,
            "SELECT public.preparation_heartbeat_dispatch_delivery(" \
              "'#{attempt_id}'::uuid, '#{token}'::uuid, now() + interval '1 day', now())",
            "42883"
          )
          expect_sqlstate(
            worker,
            "SELECT public.preparation_succeed_dispatch_delivery(" \
              "'#{attempt_id}'::uuid, '#{token}'::uuid)",
            "42501"
          )
        end

        worker.exec_params(
          "SELECT public.preparation_fail_dispatch_delivery(" \
            "$1::uuid, $2::uuid, 'transient', 'order_snapshot_unavailable', $3::uuid, NULL)",
          [ attempt_id, token, SecureRandom.uuid ]
        )
        actual_backoff = database.execute(<<~SQL, [ event_id, attempt_id ]).first.fetch("seconds")
          SELECT extract(epoch FROM (events.available_at - attempts.completed_at)) AS seconds
            FROM public.outbox_events AS events
            JOIN public.preparation_dispatch_attempts AS attempts ON attempts.id = $2::uuid
           WHERE events.id = $1::uuid
        SQL
        expect(actual_backoff.to_f).to eq(backoff_seconds.fetch(index).to_f)
      end

      database.execute(
        "UPDATE public.outbox_events SET available_at = clock_timestamp() - interval '1 second' " \
          "WHERE id = $1::uuid",
        [ event_id ]
      )
      ninth = worker.exec_params(
        "SELECT public.preparation_claim_dispatch_delivery(" \
          "$1::uuid, $1::uuid, $2::uuid, 'preparation.dispatch_consumer') AS id",
        [ event_id, SecureRandom.uuid ]
      ).first.fetch("id")
      expect(ninth).to be_nil
      expect(database.execute(
        "SELECT count(*) FROM public.preparation_dispatch_attempts WHERE outbox_event_id = $1::uuid",
        [ event_id ]
      ).getvalue(0, 0)).to eq("8")

      quarantine_id = worker.exec_params(
        "SELECT public.preparation_quarantine_dispatch_event($1::uuid) AS id",
        [ event_id ]
      ).first.fetch("id")
      replayed_id = worker.exec_params(
        "SELECT public.preparation_quarantine_dispatch_event($1::uuid) AS id",
        [ event_id ]
      ).first.fetch("id")
      expect(replayed_id).to eq(quarantine_id)
      quarantine = worker.exec_params(<<~SQL, [ quarantine_id ]).first
        SELECT reason_code, failure_reference
          FROM public.preparation_dispatch_quarantines
         WHERE id = $1::uuid
      SQL
      expect(quarantine.fetch("reason_code")).to eq("retry_budget_exhausted")
      expect(quarantine.fetch("failure_reference")).not_to be_nil
      expect(tokens.uniq.length).to eq(
        Preparation::Application::DispatchRecoveryPolicy::MAXIMUM_ATTEMPTS
      )
      expect(attempt_ids.uniq.length).to eq(
        Preparation::Application::DispatchRecoveryPolicy::MAXIMUM_ATTEMPTS
      )
    end
  end

  def install_catalog_security_fixture(database, references:, actor_id:)
    organization_id = references.fetch(:organization_id)
    category_id = SecureRandom.uuid
    product_id = SecureRandom.uuid
    variant_id = SecureRandom.uuid
    submitted_price_id = SecureRandom.uuid
    published_price_id = SecureRandom.uuid
    publication_reference = SecureRandom.uuid
    submitted_evidence = catalog_price_creation_evidence(
      id: submitted_price_id, organization_id:, brand_id: references.fetch(:brand_id),
      branch_id: references.fetch(:branch_id), variant_id:, actor_id:, amount_minor: 23_000,
      effective_from: Time.now.utc.change(usec: 0)
    )
    published_evidence = catalog_price_creation_evidence(
      id: published_price_id, organization_id:, brand_id: references.fetch(:brand_id),
      branch_id: references.fetch(:branch_id), variant_id:, actor_id:, amount_minor: 24_000,
      effective_from: Time.now.utc.change(usec: 0) + 1.day
    )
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
        id, organization_id, brand_id, branch_id, variant_id, created_by_actor_id, creation_request_id,
        amount_minor, currency_code, lifecycle_status, effective_from, submitted_at,
        creation_request_fingerprint, creation_result, lock_version, created_at, updated_at
      ) VALUES (
        '#{submitted_price_id}', '#{organization_id}', '#{references.fetch(:brand_id)}',
        '#{references.fetch(:branch_id)}', '#{variant_id}', '#{actor_id}',
        '#{submitted_evidence.fetch(:request_id)}', 23000, 'VND', 'submitted',
        '#{submitted_evidence.fetch(:effective_from)}'::timestamptz, now(),
        '#{submitted_evidence.fetch(:fingerprint)}',
        '#{submitted_evidence.fetch(:creation_result)}'::jsonb, 0, now(), now()
      );
      INSERT INTO public.catalog_price_versions (
        id, organization_id, brand_id, branch_id, variant_id, created_by_actor_id, creation_request_id,
        amount_minor, currency_code, lifecycle_status, effective_from, submitted_at,
        published_at, publication_decision_reference, creation_request_fingerprint,
        creation_result, lock_version, created_at, updated_at
      ) VALUES (
        '#{published_price_id}', '#{organization_id}', '#{references.fetch(:brand_id)}',
        '#{references.fetch(:branch_id)}', '#{variant_id}', '#{actor_id}',
        '#{published_evidence.fetch(:request_id)}', 24000, 'VND', 'published',
        '#{published_evidence.fetch(:effective_from)}'::timestamptz, now(), now(),
        '#{publication_reference}', '#{published_evidence.fetch(:fingerprint)}',
        '#{published_evidence.fetch(:creation_result)}'::jsonb, 0, now(), now()
      );
    SQL
    references.merge(
      category_id:,
      product_id:,
      variant_id:,
      submitted_price_id:,
      published_price_id:,
      publication_reference:
    )
  end

  def catalog_price_creation_evidence(
    id:, organization_id:, brand_id:, branch_id:, variant_id:, actor_id:, amount_minor:, effective_from:,
    effective_until: nil
  )
    request_id = SecureRandom.uuid
    canonical_time = effective_from.utc.iso8601(6)
    canonical_until = effective_until&.utc&.iso8601(6)
    canonical = [
      amount_minor, branch_id, brand_id, actor_id, canonical_time, canonical_until,
      organization_id, variant_id
    ]
    result = {
      id:, organization_id:, brand_id:, branch_id:, variant_id:, created_by_actor_id: actor_id,
      creation_request_id: request_id, amount_minor: amount_minor.to_s,
      currency_code: "VND", lifecycle_status: "draft", effective_from: canonical_time,
      effective_until: canonical_until, submitted_at: nil, published_at: nil, cancelled_at: nil,
      publication_decision_reference: nil, lock_version: 0
    }
    {
      request_id:,
      effective_from: canonical_time,
      effective_until: canonical_until,
      fingerprint: Digest::SHA256.hexdigest(
        canonical.map { |value| value.nil? ? "<null>" : value.to_s }.join("\u001F")
      ),
      creation_result: PG::Connection.escape_string(JSON.generate(result))
    }
  end

  def install_catalog_runtime_authorization_fixture(database, references:)
    actor_id = SecureRandom.uuid
    approver_id = SecureRandom.uuid
    session_id = SecureRandom.uuid
    role_assignment_id = SecureRandom.uuid
    assurance_id = SecureRandom.uuid
    price_assurance_id = SecureRandom.uuid
    assortment_assurance_id = SecureRandom.uuid
    order_assurance_id = SecureRandom.uuid
    order_create_assurance_id = SecureRandom.uuid
    order_confirm_assurance_id = SecureRandom.uuid
    payment_assurance_id = SecureRandom.uuid
    bank_observe_assurance_id = SecureRandom.uuid
    reconciliation_approve_assurance_id = SecureRandom.uuid
    refund_request_assurance_id = SecureRandom.uuid
    refund_approve_assurance_id = SecureRandom.uuid
    refund_execute_assurance_id = SecureRandom.uuid
    payment_review_assurance_id = SecureRandom.uuid
    locked_race_session_id = SecureRandom.uuid
    locked_race_assurance_id = SecureRandom.uuid
    second_actor_id = SecureRandom.uuid
    second_session_id = SecureRandom.uuid
    second_role_assignment_id = SecureRandom.uuid
    second_price_assurance_id = SecureRandom.uuid
    second_reconciliation_approve_assurance_id = SecureRandom.uuid
    second_refund_approve_assurance_id = SecureRandom.uuid
    staff_actor_id = SecureRandom.uuid
    staff_session_id = SecureRandom.uuid
    staff_role_assignment_id = SecureRandom.uuid
    staff_employee_id = SecureRandom.uuid
    staff_link_id = SecureRandom.uuid
    staff_branch_assignment_id = SecureRandom.uuid
    session_secret = SecureRandom.urlsafe_base64(32, padding: false)
    csrf_token = SecureRandom.urlsafe_base64(32, padding: false)
    locked_race_session_secret = SecureRandom.urlsafe_base64(32, padding: false)
    second_session_secret = SecureRandom.urlsafe_base64(32, padding: false)
    staff_session_secret = SecureRandom.urlsafe_base64(32, padding: false)
    second_csrf_token = SecureRandom.urlsafe_base64(32, padding: false)
    authentication_password = "correct horse battery staple"
    other_password = "another correct horse battery staple"
    authentication_digest = Devise::Encryptor.digest(
      Identity::Infrastructure::Persistence::UserRecord,
      authentication_password
    )
    other_digest = Devise::Encryptor.digest(
      Identity::Infrastructure::Persistence::UserRecord,
      other_password
    )
    disabled_id = SecureRandom.uuid
    now = Time.now.utc
    database.execute(<<~SQL)
      INSERT INTO public.users (
        id, organization_id, brand_id, username, account_name, classification,
        security_version, status, encrypted_password, failed_attempts, lock_version,
        created_at, updated_at
      ) VALUES
        ('#{approver_id}', '#{references.fetch(:organization_id)}', '#{references.fetch(:brand_id)}',
          'security-approver', 'security-approver', 'manager', 1, 'active',
          '#{other_digest}', 2, 0, now(), now()),
        ('#{actor_id}', '#{references.fetch(:organization_id)}', '#{references.fetch(:brand_id)}',
          'security-owner', 'security-owner', 'manager', 1, 'active',
          '#{authentication_digest}', 0, 0, now(), now()),
        ('#{second_actor_id}', '#{references.fetch(:organization_id)}', '#{references.fetch(:brand_id)}',
          'security-owner-two', 'security-owner-two', 'manager', 1, 'active',
          '#{other_digest}', 0, 0, now(), now()),
        ('#{staff_actor_id}', '#{references.fetch(:organization_id)}', '#{references.fetch(:brand_id)}',
          'security-staff', 'security-staff', 'staff', 1, 'active',
          '#{other_digest}', 0, 0, now(), now()),
        ('#{disabled_id}', '#{references.fetch(:organization_id)}', '#{references.fetch(:brand_id)}',
          'security-disabled', 'security-disabled', 'manager', 1, 'suspended',
          '#{other_digest}', 0, 0, now(), now());
      INSERT INTO public.authentication_sessions (
        id, user_id, secret_verifier_digest, csrf_verifier_digest, authenticated_at,
        last_seen_at, idle_expires_at, absolute_expires_at, lock_version, created_at, updated_at
      ) VALUES
      (
        '#{session_id}', '#{actor_id}', '#{Digest::SHA256.hexdigest(session_secret)}',
        '#{Digest::SHA256.hexdigest(csrf_token)}', now(), now(), now() + interval '30 minutes',
        now() + interval '12 hours', 0, now(), now()
      ),
      (
        '#{locked_race_session_id}', '#{actor_id}',
        '#{Digest::SHA256.hexdigest(locked_race_session_secret)}',
        '#{Digest::SHA256.hexdigest('locked-race-csrf')}', now(), now(),
        now() + interval '30 minutes', now() + interval '12 hours', 0, now(), now()
      ),
      (
        '#{second_session_id}', '#{second_actor_id}',
        '#{Digest::SHA256.hexdigest(second_session_secret)}',
        '#{Digest::SHA256.hexdigest(second_csrf_token)}', now(), now(),
        now() + interval '30 minutes', now() + interval '12 hours', 0, now(), now()
      ),
      (
        '#{staff_session_id}', '#{staff_actor_id}',
        '#{Digest::SHA256.hexdigest(staff_session_secret)}',
        '#{Digest::SHA256.hexdigest('staff-csrf')}', now(), now(),
        now() + interval '30 minutes', now() + interval '12 hours', 0, now(), now()
      );
      INSERT INTO public.role_assignments (
        id, user_id, organization_id, brand_id, branch_id, role_code,
        effective_from, owner_approval_reference,
        approved_by_user_id, lock_version, created_at, updated_at
      ) VALUES
      (
        '#{role_assignment_id}', '#{actor_id}', '#{references.fetch(:organization_id)}',
        NULL, NULL, 'owner', now() - interval '1 hour', '#{SecureRandom.uuid}',
        '#{approver_id}', 0, now(), now()
      ),
      (
        '#{second_role_assignment_id}', '#{second_actor_id}', '#{references.fetch(:organization_id)}',
        NULL, NULL, 'owner', now() - interval '1 hour', '#{SecureRandom.uuid}',
        '#{approver_id}', 0, now(), now()
      ),
      (
        '#{staff_role_assignment_id}', '#{staff_actor_id}', '#{references.fetch(:organization_id)}',
        '#{references.fetch(:brand_id)}', '#{references.fetch(:branch_id)}', 'staff',
        now() - interval '1 hour', '#{SecureRandom.uuid}', '#{approver_id}', 0, now(), now()
      );
      INSERT INTO public.employees (
        id, organization_id, lock_version, created_at, updated_at
      ) VALUES (
        '#{staff_employee_id}', '#{references.fetch(:organization_id)}', 0, now(), now()
      );
      INSERT INTO public.user_employee_links (
        id, user_id, employee_id, organization_id, effective_from,
        owner_approval_reference, approved_by_user_id, lock_version, created_at, updated_at
      ) VALUES (
        '#{staff_link_id}', '#{staff_actor_id}', '#{staff_employee_id}',
        '#{references.fetch(:organization_id)}', now() - interval '1 hour',
        '#{SecureRandom.uuid}', '#{approver_id}', 0, now(), now()
      );
      INSERT INTO public.employee_branch_assignments (
        id, organization_id, brand_id, employee_id, branch_id, assignment_kind,
        effective_from, reason, owner_approval_reference, approved_by_actor_reference,
        lock_version, created_at, updated_at
      ) VALUES (
        '#{staff_branch_assignment_id}', '#{references.fetch(:organization_id)}',
        '#{references.fetch(:brand_id)}', '#{staff_employee_id}',
        '#{references.fetch(:branch_id)}', 'primary', now() - interval '1 hour',
        'Security settlement fencing fixture', '#{SecureRandom.uuid}', '#{approver_id}',
        0, now(), now()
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
        '#{assortment_assurance_id}', '#{session_id}', '#{actor_id}',
        '#{references.fetch(:organization_id)}', 'catalog.branch_assortment.manage', 'test',
        now() - interval '1 minute', now() + interval '10 minutes', now(), now()
      ),
      (
        '#{order_assurance_id}', '#{session_id}', '#{actor_id}',
        '#{references.fetch(:organization_id)}', 'pos.orders.update', 'test',
        now() - interval '1 minute', now() + interval '10 minutes', now(), now()
      ),
      (
        '#{order_create_assurance_id}', '#{session_id}', '#{actor_id}',
        '#{references.fetch(:organization_id)}', 'pos.orders.create', 'test',
        now() - interval '1 minute', now() + interval '10 minutes', now(), now()
      ),
      (
        '#{order_confirm_assurance_id}', '#{session_id}', '#{actor_id}',
        '#{references.fetch(:organization_id)}', 'pos.orders.confirm', 'test',
        now() - interval '1 minute', now() + interval '10 minutes', now(), now()
      ),
      (
        '#{payment_assurance_id}', '#{session_id}', '#{actor_id}',
        '#{references.fetch(:organization_id)}', 'pos.payments.cash.confirm', 'test',
        now() - interval '1 minute', now() + interval '10 minutes', now(), now()
      ),
      (
        '#{bank_observe_assurance_id}', '#{session_id}', '#{actor_id}',
        '#{references.fetch(:organization_id)}', 'pos.payments.bank.observe', 'test',
        now() - interval '1 minute', now() + interval '10 minutes', now(), now()
      ),
      (
        '#{reconciliation_approve_assurance_id}', '#{session_id}', '#{actor_id}',
        '#{references.fetch(:organization_id)}', 'pos.payments.reconciliation.approve', 'test',
        now() - interval '1 minute', now() + interval '10 minutes', now(), now()
      ),
      (
        '#{refund_request_assurance_id}', '#{session_id}', '#{actor_id}',
        '#{references.fetch(:organization_id)}', 'pos.payments.refund.request', 'test',
        now() - interval '1 minute', now() + interval '10 minutes', now(), now()
      ),
      (
        '#{refund_approve_assurance_id}', '#{session_id}', '#{actor_id}',
        '#{references.fetch(:organization_id)}', 'pos.payments.refund.approve', 'test',
        now() - interval '1 minute', now() + interval '10 minutes', now(), now()
      ),
      (
        '#{refund_execute_assurance_id}', '#{session_id}', '#{actor_id}',
        '#{references.fetch(:organization_id)}', 'pos.payments.refund.execute', 'test',
        now() - interval '1 minute', now() + interval '10 minutes', now(), now()
      ),
      (
        '#{payment_review_assurance_id}', '#{session_id}', '#{actor_id}',
        '#{references.fetch(:organization_id)}', 'pos.payments.review.read', 'test',
        now() - interval '1 minute', now() + interval '10 minutes', now(), now()
      ),
      (
        '#{locked_race_assurance_id}', '#{locked_race_session_id}', '#{actor_id}',
        '#{references.fetch(:organization_id)}', 'catalog.category.manage', 'test',
        now() - interval '1 minute', now() + interval '10 minutes', now(), now()
      ),
      (
        '#{second_price_assurance_id}', '#{second_session_id}', '#{second_actor_id}',
        '#{references.fetch(:organization_id)}', 'catalog.price.manage', 'test',
        now() - interval '1 minute', now() + interval '10 minutes', now(), now()
      ),
      (
        '#{second_reconciliation_approve_assurance_id}', '#{second_session_id}', '#{second_actor_id}',
        '#{references.fetch(:organization_id)}', 'pos.payments.reconciliation.approve', 'test',
        now() - interval '1 minute', now() + interval '10 minutes', now(), now()
      ),
      (
        '#{second_refund_approve_assurance_id}', '#{second_session_id}', '#{second_actor_id}',
        '#{references.fetch(:organization_id)}', 'pos.payments.refund.approve', 'test',
        now() - interval '1 minute', now() + interval '10 minutes', now(), now()
      );
    SQL
    {
      actor_id:,
      approver_id:,
      disabled_id:,
      session_id:,
      role_assignment_id:,
      assurance_id:,
      assortment_assurance_id:,
      order_assurance_id:,
      order_create_assurance_id:,
      order_confirm_assurance_id:,
      payment_assurance_id:,
      bank_observe_assurance_id:,
      reconciliation_approve_assurance_id:,
      refund_request_assurance_id:,
      refund_approve_assurance_id:,
      refund_execute_assurance_id:,
      payment_review_assurance_id:,
      price_assurance_id:,
      session_secret:,
      csrf_token:,
      authentication_password:,
      disabled_authentication_password: other_password,
      correlation_id: SecureRandom.uuid,
      second_owner: {
        actor_id: second_actor_id,
        session_id: second_session_id,
        role_assignment_id: second_role_assignment_id,
        assurance_id: second_price_assurance_id,
        reconciliation_approve_assurance_id: second_reconciliation_approve_assurance_id,
        refund_approve_assurance_id: second_refund_approve_assurance_id,
        session_secret: second_session_secret,
        csrf_token: second_csrf_token,
        correlation_id: SecureRandom.uuid
      },
      locked_race: {
        actor_id:,
        session_id: locked_race_session_id,
        role_assignment_id:,
        assurance_id: locked_race_assurance_id,
        session_secret: locked_race_session_secret,
        correlation_id: SecureRandom.uuid
      },
      staff: {
        actor_id: staff_actor_id,
        session_id: staff_session_id,
        role_assignment_id: staff_role_assignment_id,
        employee_id: staff_employee_id,
        branch_assignment_id: staff_branch_assignment_id,
        session_secret: staff_session_secret,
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
            '#{authorization.fetch(:role_assignment_id)}'::uuid, NULL::uuid, NULL::varchar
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

  def exercise_runtime_assortment_envelopes(runtime, database:, references:, authorization:)
    assortment_id = SecureRandom.uuid
    menu_id = SecureRandom.uuid

    runtime.exec("BEGIN")
    context = open_catalog_assortment_mutation(
      runtime, references:, authorization:, target_id: assortment_id
    )
    runtime.exec_params("SELECT public.catalog_lock_runtime_authorization($1::uuid)", [ context ])
    runtime.exec(<<~SQL)
      INSERT INTO public.catalog_branch_assortments (
        id, organization_id, brand_id, branch_id, variant_id, included, available,
        position, lock_version, created_at, updated_at
      ) VALUES (
        '#{assortment_id}', '#{references.fetch(:organization_id)}',
        '#{references.fetch(:brand_id)}', '#{references.fetch(:branch_id)}',
        '#{references.fetch(:variant_id)}', true, true, 0, 0, now(), now()
      );
      INSERT INTO public.catalog_branch_menus (
        id, organization_id, brand_id, branch_id, publication_status,
        publication_revision, lock_version, created_at, updated_at
      ) VALUES (
        '#{menu_id}', '#{references.fetch(:organization_id)}', '#{references.fetch(:brand_id)}',
        '#{references.fetch(:branch_id)}', 'draft', 0, 0, now(), now()
      );
    SQL
    evidence = runtime.exec_params(
      "SELECT * FROM public.catalog_runtime_mutation_evidence($1::uuid)", [ context ]
    ).first
    expect(JSON.parse(evidence.fetch("after_state")).pluck("table_name")).to contain_exactly(
      "catalog_branch_assortments", "catalog_branch_menus"
    )
    append_catalog_assortment_event(
      runtime, context:, target_id: assortment_id, evidence:, references:, authorization:
    )
    runtime.exec_params(
      "SELECT public.catalog_complete_runtime_mutation($1::uuid, $2::uuid)",
      [ context, context ]
    )
    runtime.exec("COMMIT")

    runtime.exec("BEGIN")
    no_op_context = open_catalog_assortment_mutation(
      runtime, references:, authorization:, target_id: assortment_id
    )
    runtime.exec_params(
      "SELECT public.catalog_lock_runtime_authorization($1::uuid)", [ no_op_context ]
    )
    runtime.exec_params(
      "UPDATE public.catalog_branch_assortments " \
        "SET lock_version = lock_version WHERE id = $1::uuid",
      [ assortment_id ]
    )
    no_op_evidence = runtime.exec_params(
      "SELECT * FROM public.catalog_runtime_mutation_evidence($1::uuid)", [ no_op_context ]
    ).first
    no_op_rows = JSON.parse(no_op_evidence.fetch("after_state"))
    expect(no_op_rows.pluck("table_name")).to eq([ "catalog_branch_assortments" ])
    expect(no_op_evidence.fetch("before_state")).to eq(no_op_evidence.fetch("after_state"))
    append_catalog_assortment_event(
      runtime, context: no_op_context, target_id: assortment_id, evidence: no_op_evidence,
      references:, authorization:
    )
    runtime.exec_params(
      "SELECT public.catalog_complete_runtime_mutation($1::uuid, $2::uuid)",
      [ no_op_context, no_op_context ]
    )
    runtime.exec("COMMIT")

    original_position = runtime.exec_params(
      "SELECT position FROM public.catalog_branch_assortments WHERE id = $1::uuid",
      [ assortment_id ]
    ).first.fetch("position")

    runtime.exec("BEGIN")
    first_row_failure = open_catalog_assortment_mutation(
      runtime, references:, authorization:, target_id: assortment_id
    )
    runtime.exec_params(
      "SELECT public.catalog_lock_runtime_authorization($1::uuid)", [ first_row_failure ]
    )
    runtime.exec_params(
      "UPDATE public.catalog_branch_assortments " \
        "SET position = position + 1, lock_version = lock_version + 1 WHERE id = $1::uuid",
      [ assortment_id ]
    )
    expect_sqlstate(runtime, "COMMIT", "42501")
    expect(runtime.exec_params(
      "SELECT position FROM public.catalog_branch_assortments WHERE id = $1::uuid",
      [ assortment_id ]
    ).first.fetch("position")).to eq(original_position)

    runtime.exec("BEGIN")
    second_row_failure = open_catalog_assortment_mutation(
      runtime, references:, authorization:, target_id: assortment_id
    )
    runtime.exec_params(
      "SELECT public.catalog_lock_runtime_authorization($1::uuid)", [ second_row_failure ]
    )
    runtime.exec_params(
      "UPDATE public.catalog_branch_assortments " \
        "SET position = position + 1, lock_version = lock_version + 1 WHERE id = $1::uuid",
      [ assortment_id ]
    )
    runtime.exec_params(
      "UPDATE public.catalog_branch_menus SET lock_version = lock_version WHERE id = $1::uuid",
      [ menu_id ]
    )
    expect_sqlstate(runtime, "COMMIT", "42501")
    expect(runtime.exec_params(
      "SELECT position FROM public.catalog_branch_assortments WHERE id = $1::uuid",
      [ assortment_id ]
    ).first.fetch("position")).to eq(original_position)

    database.execute(<<~SQL)
      UPDATE public.catalog_branch_menus
      SET publication_status = 'published', published_at = now(),
          publication_revision = publication_revision + 1, lock_version = lock_version + 1
      WHERE id = '#{menu_id}'::uuid
    SQL
    runtime.exec("BEGIN")
    missing_secondary_context = open_catalog_assortment_mutation(
      runtime, references:, authorization:, target_id: assortment_id
    )
    runtime.exec_params(
      "SELECT public.catalog_lock_runtime_authorization($1::uuid)", [ missing_secondary_context ]
    )
    runtime.exec_params(
      "UPDATE public.catalog_branch_assortments " \
        "SET position = position + 1, lock_version = lock_version + 1 WHERE id = $1::uuid",
      [ assortment_id ]
    )
    missing_secondary_evidence = runtime.exec_params(
      "SELECT * FROM public.catalog_runtime_mutation_evidence($1::uuid)",
      [ missing_secondary_context ]
    ).first
    append_catalog_assortment_event(
      runtime,
      context: missing_secondary_context,
      target_id: assortment_id,
      evidence: missing_secondary_evidence,
      references:,
      authorization:
    )
    expect_sqlstate(
      runtime,
      "SELECT public.catalog_complete_runtime_mutation(" \
        "'#{missing_secondary_context}'::uuid, '#{missing_secondary_context}'::uuid)",
      "42501"
    )
    runtime.exec("ROLLBACK")
    database.execute(<<~SQL)
      UPDATE public.catalog_branch_menus
      SET publication_status = 'draft', published_at = NULL
      WHERE id = '#{menu_id}'::uuid
    SQL

    runtime.exec("BEGIN")
    unexpected_row_context = open_catalog_assortment_mutation(
      runtime, references:, authorization:, target_id: assortment_id
    )
    runtime.exec_params(
      "SELECT public.catalog_lock_runtime_authorization($1::uuid)", [ unexpected_row_context ]
    )
    runtime.exec_params(
      "UPDATE public.catalog_branch_assortments SET lock_version = lock_version WHERE id = $1::uuid",
      [ assortment_id ]
    )
    expect_sqlstate(
      runtime,
      "UPDATE public.categories SET lock_version = lock_version " \
        "WHERE id = '#{references.fetch(:category_id)}'::uuid",
      "42501"
    )
    runtime.exec("ROLLBACK")

    runtime.exec("BEGIN")
    duplicate_context = open_catalog_assortment_mutation(
      runtime, references:, authorization:, target_id: assortment_id
    )
    runtime.exec_params(
      "SELECT public.catalog_lock_runtime_authorization($1::uuid)", [ duplicate_context ]
    )
    runtime.exec_params(
      "UPDATE public.catalog_branch_assortments SET lock_version = lock_version WHERE id = $1::uuid",
      [ assortment_id ]
    )
    expect_sqlstate(
      runtime,
      "UPDATE public.catalog_branch_assortments SET lock_version = lock_version " \
        "WHERE id = '#{assortment_id}'::uuid",
      "42501"
    )
    runtime.exec("ROLLBACK")

    cross_organization_id = SecureRandom.uuid
    runtime.exec("BEGIN")
    cross_organization_context = open_catalog_assortment_mutation(
      runtime, references:, authorization:, target_id: cross_organization_id
    )
    runtime.exec_params(
      "SELECT public.catalog_lock_runtime_authorization($1::uuid)", [ cross_organization_context ]
    )
    expect_sqlstate(
      runtime,
      <<~SQL,
        INSERT INTO public.catalog_branch_assortments (
          id, organization_id, brand_id, branch_id, variant_id, included, available,
          position, lock_version, created_at, updated_at
        ) VALUES (
          '#{cross_organization_id}', '#{references.fetch(:other_organization_id)}',
          '#{references.fetch(:brand_id)}', '#{references.fetch(:branch_id)}',
          '#{references.fetch(:variant_id)}', true, true, 0, 0, now(), now()
        )
      SQL
      "42501"
    )
    runtime.exec("ROLLBACK")

    runtime.exec("BEGIN")
    missing_primary_context = open_catalog_assortment_mutation(
      runtime, references:, authorization:, target_id: SecureRandom.uuid
    )
    runtime.exec_params(
      "SELECT public.catalog_lock_runtime_authorization($1::uuid)", [ missing_primary_context ]
    )
    expect_sqlstate(
      runtime,
      "UPDATE public.catalog_branch_menus SET updated_at = clock_timestamp(), " \
        "lock_version = lock_version + 1 WHERE id = '#{menu_id}'::uuid",
      "42501"
    )
  ensure
    runtime.exec("ROLLBACK") if runtime.transaction_status != PG::PQTRANS_IDLE
  end

  def open_catalog_assortment_mutation(runtime, references:, authorization:, target_id:)
    runtime.exec_params(
      <<~SQL,
        SELECT public.catalog_open_runtime_mutation(
          'assortment_upsert', $1::varchar, $2::uuid, $3::uuid, $4::uuid,
          $5::uuid, $6::uuid, $7::uuid, $8::uuid, $9::uuid, $10::uuid, $11::varchar
        ) AS context_id
      SQL
      [
        authorization.fetch(:session_secret), references.fetch(:organization_id),
        references.fetch(:brand_id), references.fetch(:branch_id),
        authorization.fetch(:actor_id), authorization.fetch(:session_id),
        authorization.fetch(:correlation_id), authorization.fetch(:assortment_assurance_id),
        authorization.fetch(:role_assignment_id), target_id, nil
      ]
    ).first.fetch("context_id")
  end

  def append_catalog_assortment_event(
    runtime, context:, target_id:, evidence:, references:, authorization:
  )
    metadata = PG::Connection.escape_string(JSON.generate(
      "operation" => "assortment_upsert",
      "brand_reference" => references.fetch(:brand_id),
      "branch_reference" => references.fetch(:branch_id),
      "capability" => "catalog.branch_assortment.manage",
      "assurance_reference" => authorization.fetch(:assortment_assurance_id),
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
        'b4000000-0000-4000-8000-000000000108'::uuid, 'security_critical'::varchar,
        'catalog.commercial_administration'::varchar,
        '#{evidence.fetch("stable_attempt_key")}'::varchar,
        'catalog.branch_assortment.changed'::varchar, 2::smallint, now(),
        '#{authorization.fetch(:actor_id)}'::uuid, '#{authorization.fetch(:session_id)}'::uuid,
        '#{authorization.fetch(:correlation_id)}'::uuid, NULL::uuid,
        'catalog.branch_assortment'::varchar,
        '#{target_id}'::uuid, 'succeeded'::varchar, '#{metadata}'::jsonb
      )
    SQL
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
      %w[
        session_mfa_assurances business_action_assurances business_authentication_events
        business_webauthn_accounts business_webauthn_ceremonies business_webauthn_credentials
      ].each do |table|
        expect_sqlstate(executor, "SELECT * FROM public.#{table}", "42501")
        expect_sqlstate(executor, "INSERT INTO public.#{table} DEFAULT VALUES", "42501")
        expect_sqlstate(executor, "UPDATE public.#{table} SET user_id = user_id WHERE false", "42501")
      end
      expect_sqlstate(
        executor,
        "SELECT public.catalog_open_runtime_mutation(" \
          "'category_create', 'secret', '#{references.fetch(:organization_id)}'::uuid, " \
          "'#{references.fetch(:brand_id)}'::uuid, NULL, '#{authorization.fetch(:actor_id)}'::uuid, " \
          "'#{authorization.fetch(:session_id)}'::uuid, '#{SecureRandom.uuid}'::uuid, " \
          "'#{authorization.fetch(:assurance_id)}'::uuid, " \
          "'#{authorization.fetch(:role_assignment_id)}'::uuid, NULL, NULL)",
        "42501"
      )

      expect_sqlstate(
        executor,
        "SELECT public.identity_issue_authentication_session(" \
          "'#{authorization.fetch(:actor_id)}'::uuid, '#{SecureRandom.uuid}'::uuid, " \
          "repeat('0', 64), repeat('1', 64), now())",
        "42883"
      )
      authenticated = executor.exec_params(
        "SELECT * FROM public.identity_authenticate_session($1::uuid, $2::varchar)",
        [ authorization.fetch(:session_id), authorization.fetch(:session_secret) ]
      ).first
      expect(authenticated.fetch("user_id")).to eq(authorization.fetch(:actor_id))
      validated = executor.exec_params(
        "SELECT * FROM public.identity_validate_session($1::uuid, $2::varchar)",
        [ authorization.fetch(:session_id), authorization.fetch(:session_secret) ]
      ).first
      expect(validated.fetch("user_id")).to eq(authorization.fetch(:actor_id))
      expect(executor.exec_params(
        "SELECT public.identity_verify_session_csrf(" \
          "$1::uuid, $2::uuid, $3::varchar, $4::varchar) AS verified",
        [
          authorization.fetch(:session_id), authorization.fetch(:actor_id),
          authorization.fetch(:session_secret), authorization.fetch(:csrf_token)
        ]
      ).first.fetch("verified")).to eq("t")
      expect_sqlstate(
        executor,
        "SELECT public.identity_revoke_authentication_session(" \
          "'#{authorization.fetch(:session_id)}'::uuid, " \
          "#{executor.escape_literal(authorization.fetch(:session_secret))}, 'forbidden')",
        "42501"
      )

      rejected = executor.exec_params(
        "SELECT * FROM public.identity_authenticate_credentials($1::uuid, $2::varchar, $3::varchar)",
        [ references.fetch(:organization_id), "security-owner", "wrong credential proof" ]
      )
      expect(rejected.ntuples).to eq(0)
      webauthn_context = executor.exec_params(
        "SELECT * FROM public.identity_business_webauthn_authentication_context(" \
          "$1::uuid, $2::varchar, $3::uuid)",
        [ references.fetch(:organization_id), "missing-webauthn-user", references.fetch(:branch_id) ]
      )
      expect(webauthn_context.ntuples).to eq(0)

      issued = executor.exec_params(
        "SELECT * FROM public.identity_authenticate_credentials($1::uuid, $2::varchar, $3::varchar)",
        [
          references.fetch(:organization_id),
          "security-owner",
          authorization.fetch(:authentication_password)
        ]
      ).first
      expect(issued.fetch("user_id")).to eq(authorization.fetch(:actor_id))
      expect(issued.fetch("session_id")).not_to eq(authorization.fetch(:session_id))
      expect(issued.fetch("session_secret")).to match(/\A[-_A-Za-z0-9]{43}\z/)
      expect(issued.fetch("csrf_token")).to match(/\A[-_A-Za-z0-9]{43}\z/)
      expect(
        Time.parse(issued.fetch("absolute_expires_at")) - Time.parse(issued.fetch("idle_expires_at"))
      ).to be_within(1.second).of(11.5.hours)
      expect(database.query_value(<<~SQL)).to eq("2")
        SELECT failed_attempts FROM public.users
        WHERE id = '#{authorization.fetch(:approver_id)}'::uuid
      SQL

      rotated = executor.exec_params(
        "SELECT * FROM public.identity_authenticate_credentials($1::uuid, $2::varchar, $3::varchar)",
        [
          references.fetch(:organization_id),
          "security-owner",
          authorization.fetch(:authentication_password)
        ]
      ).first
      expect(rotated.fetch("session_id")).not_to eq(issued.fetch("session_id"))
      expect(rotated.fetch("session_secret")).not_to eq(issued.fetch("session_secret"))
      expect(rotated.fetch("csrf_token")).not_to eq(issued.fetch("csrf_token"))

      disabled = executor.exec_params(
        "SELECT * FROM public.identity_authenticate_credentials($1::uuid, $2::varchar, $3::varchar)",
        [
          references.fetch(:organization_id),
          "security-disabled",
          authorization.fetch(:disabled_authentication_password)
        ]
      )
      expect(disabled.ntuples).to eq(0)

      database.execute(<<~SQL)
        UPDATE public.users
        SET status = 'active', failed_attempts = 5,
            locked_at = clock_timestamp() - interval '16 minutes'
        WHERE id = '#{authorization.fetch(:disabled_id)}'::uuid
      SQL
      expired_lock_failure = executor.exec_params(
        "SELECT * FROM public.identity_authenticate_credentials($1::uuid, $2::varchar, $3::varchar)",
        [ references.fetch(:organization_id), "security-disabled", "wrong after expired lock" ]
      )
      expect(expired_lock_failure.ntuples).to eq(0)
      expect(database.execute(<<~SQL).first).to include("failed_attempts" => "1", "locked" => "f")
        SELECT failed_attempts, (locked_at IS NOT NULL) AS locked
        FROM public.users
        WHERE id = '#{authorization.fetch(:disabled_id)}'::uuid
      SQL
    end
  end

  def exercise_backup_reader(database, username, password)
    with_runtime_login(database, username, password) do |reader|
      expect(reader.exec("SELECT count(*) FROM public.schema_migrations").getvalue(0, 0).to_i).to be > 0
      expect(reader.exec("SELECT count(*) FROM public.users").getvalue(0, 0).to_i).to be > 0
      expect_sqlstate(reader, "UPDATE public.users SET status = status WHERE false", "42501")
      expect_sqlstate(reader, "INSERT INTO public.users DEFAULT VALUES", "42501")
      expect_sqlstate(reader, "CREATE TABLE public.backup_reader_escape(id integer)", "42501")
      expect_sqlstate(
        reader,
        "SELECT * FROM public.identity_authenticate_session(" \
          "'#{SecureRandom.uuid}'::uuid, 'forbidden')",
        "42501"
      )
      expect_sqlstate(
        reader,
        "SELECT * FROM public.identity_validate_session(" \
          "'#{SecureRandom.uuid}'::uuid, 'forbidden')",
        "42501"
      )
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

  def exercise_catalog_authorization_locked_invalidation_races(
    database, username, password, references:, authorization:
  )
    cases = [
      {
        label: "User lockout",
        mutation: "UPDATE public.users SET locked_at = clock_timestamp(), " \
          "lock_version = lock_version + 1, updated_at = now() " \
          "WHERE id = '#{authorization.fetch(:actor_id)}'::uuid",
        verification: "SELECT (locked_at IS NOT NULL)::text FROM public.users " \
          "WHERE id = '#{authorization.fetch(:actor_id)}'::uuid",
        expected: "true",
        restore: "UPDATE public.users SET locked_at = NULL, failed_attempts = 0, " \
          "lock_version = lock_version + 1, updated_at = now() " \
          "WHERE id = '#{authorization.fetch(:actor_id)}'::uuid"
      },
      {
        label: "User disablement",
        mutation: "UPDATE public.users SET status = 'suspended' " \
          "WHERE id = '#{authorization.fetch(:actor_id)}'::uuid",
        verification: "SELECT status FROM public.users " \
          "WHERE id = '#{authorization.fetch(:actor_id)}'::uuid",
        expected: "suspended",
        restore: "UPDATE public.users SET status = 'active' " \
          "WHERE id = '#{authorization.fetch(:actor_id)}'::uuid; " \
          "UPDATE public.authentication_sessions SET revoked_at = NULL, revocation_reason = NULL " \
          "WHERE user_id = '#{authorization.fetch(:actor_id)}'::uuid; " \
          "ALTER TABLE public.session_mfa_assurances " \
          "DISABLE TRIGGER session_mfa_assurances_protect_history; " \
          "UPDATE public.session_mfa_assurances SET invalidated_at = NULL, " \
          "invalidation_reference = NULL, updated_at = now() " \
          "WHERE user_id = '#{authorization.fetch(:actor_id)}'::uuid; " \
          "ALTER TABLE public.session_mfa_assurances " \
          "ENABLE TRIGGER session_mfa_assurances_protect_history"
      },
      {
        label: "Role Assignment revocation",
        mutation: "UPDATE public.role_assignments SET terminated_at = now(), " \
          "termination_approval_reference = '#{SecureRandom.uuid}'::uuid, " \
          "terminated_by_user_id = '#{authorization.fetch(:approver_id)}'::uuid, " \
          "lock_version = lock_version + 1, updated_at = now() + interval '1 microsecond' " \
          "WHERE id = '#{authorization.fetch(:role_assignment_id)}'::uuid",
        verification: "SELECT (terminated_at IS NOT NULL)::text FROM public.role_assignments " \
          "WHERE id = '#{authorization.fetch(:role_assignment_id)}'::uuid",
        expected: "true",
        restore: "ALTER TABLE public.role_assignments " \
          "DISABLE TRIGGER role_assignments_protect_history; " \
          "UPDATE public.role_assignments SET terminated_at = NULL, " \
          "termination_approval_reference = NULL, terminated_by_user_id = NULL, " \
          "lock_version = lock_version - 1, updated_at = now() " \
          "WHERE id = '#{authorization.fetch(:role_assignment_id)}'::uuid; " \
          "ALTER TABLE public.role_assignments ENABLE TRIGGER role_assignments_protect_history"
      },
      {
        label: "MFA invalidation",
        mutation: "UPDATE public.session_mfa_assurances SET invalidated_at = now(), " \
          "invalidation_reference = '#{SecureRandom.uuid}'::uuid, " \
          "updated_at = now() + interval '1 microsecond' " \
          "WHERE id = '#{authorization.fetch(:assurance_id)}'::uuid",
        verification: "SELECT (invalidated_at IS NOT NULL)::text " \
          "FROM public.session_mfa_assurances " \
          "WHERE id = '#{authorization.fetch(:assurance_id)}'::uuid",
        expected: "true",
        restore: "ALTER TABLE public.session_mfa_assurances " \
          "DISABLE TRIGGER session_mfa_assurances_protect_history; " \
          "UPDATE public.session_mfa_assurances SET invalidated_at = NULL, " \
          "invalidation_reference = NULL, updated_at = now() " \
          "WHERE id = '#{authorization.fetch(:assurance_id)}'::uuid; " \
          "ALTER TABLE public.session_mfa_assurances " \
          "ENABLE TRIGGER session_mfa_assurances_protect_history"
      }
    ]

    cases.each do |test_case|
      marker = "catalog-lock-order-#{SecureRandom.hex(6)}"
      mutation = nil
      with_runtime_login(database, username, password) do |runtime|
        runtime.exec("BEGIN")
        context = open_catalog_category_mutation(runtime, references:, authorization:)
        runtime.exec_params("SELECT public.catalog_lock_runtime_authorization($1::uuid)", [ context ])
        mutation = Thread.new do
          database.execute("#{test_case.fetch(:mutation)} /* #{marker} */")
        end
        wait_for_revocation_lock(database, marker:)
        runtime.exec("ROLLBACK")
        mutation.value
      ensure
        runtime.exec("ROLLBACK") if runtime.transaction_status != PG::PQTRANS_IDLE
      end
      expect(database.query_value(test_case.fetch(:verification))).to eq(test_case.fetch(:expected)),
        test_case.fetch(:label)
      database.execute(test_case.fetch(:restore))
    ensure
      mutation&.join(5)
      raise "#{test_case.fetch(:label)} worker did not finish" if mutation&.alive?
    end
  end

  def exercise_mfa_expiration_during_open_catalog_transaction(
    database, username, password, references:, authorization:
  )
    database.execute(<<~SQL)
      ALTER TABLE public.session_mfa_assurances
        DISABLE TRIGGER session_mfa_assurances_protect_history;
      UPDATE public.session_mfa_assurances
      SET expires_at = clock_timestamp() + interval '250 milliseconds', updated_at = now()
      WHERE id = '#{authorization.fetch(:assurance_id)}'::uuid;
      ALTER TABLE public.session_mfa_assurances
        ENABLE TRIGGER session_mfa_assurances_protect_history;
    SQL
    with_runtime_login(database, username, password) do |runtime|
      runtime.exec("BEGIN")
      context = open_catalog_category_mutation(runtime, references:, authorization:)
      sleep 0.3
      expect_sqlstate(
        runtime,
        "SELECT public.catalog_lock_runtime_authorization('#{context}'::uuid)",
        "42501"
      )
    ensure
      runtime.exec("ROLLBACK") if runtime.transaction_status != PG::PQTRANS_IDLE
    end
  ensure
    database.execute(<<~SQL) if authorization
      ALTER TABLE public.session_mfa_assurances
        DISABLE TRIGGER session_mfa_assurances_protect_history;
      UPDATE public.session_mfa_assurances
      SET expires_at = now() + interval '10 minutes', updated_at = now()
      WHERE id = '#{authorization.fetch(:assurance_id)}'::uuid;
      ALTER TABLE public.session_mfa_assurances
        ENABLE TRIGGER session_mfa_assurances_protect_history;
    SQL
  end

  def exercise_catalog_authorization_invalidation_checks(
    database, username, password, references:, authorization:
  )
    checks = [
      [
        "actively locked User",
        "UPDATE public.users SET locked_at = clock_timestamp() " \
          "WHERE id = '#{authorization.fetch(:actor_id)}'::uuid",
        "UPDATE public.users SET locked_at = NULL, failed_attempts = 0 " \
          "WHERE id = '#{authorization.fetch(:actor_id)}'::uuid"
      ],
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

  def exercise_catalog_active_lockout(runtime, database:, references:, authorization:)
    category_count = database.query_value("SELECT count(*) FROM public.categories")
    audit_count = database.query_value("SELECT count(*) FROM public.organization_audit_events")
    database.execute(<<~SQL)
      UPDATE public.users
      SET locked_at = clock_timestamp(), failed_attempts = 5,
          lock_version = lock_version + 1, updated_at = clock_timestamp()
      WHERE id = '#{authorization.fetch(:actor_id)}'::uuid
    SQL
    expect_catalog_open_rejected(runtime, references:, authorization:)
    expect_sqlstate(
      runtime,
      "UPDATE public.categories SET name = name WHERE id IS NOT NULL",
      "42501"
    )
    expect(database.query_value("SELECT count(*) FROM public.categories")).to eq(category_count)
    expect(database.query_value("SELECT count(*) FROM public.organization_audit_events")).to eq(audit_count)

    database.execute(<<~SQL)
      UPDATE public.users
      SET locked_at = clock_timestamp() - interval '16 minutes',
          lock_version = lock_version + 1, updated_at = clock_timestamp()
      WHERE id = '#{authorization.fetch(:actor_id)}'::uuid
    SQL
    runtime.exec("BEGIN")
    context = open_catalog_category_mutation(runtime, references:, authorization:)
    runtime.exec_params("SELECT public.catalog_lock_runtime_authorization($1::uuid)", [ context ])
    runtime.exec("ROLLBACK")
  ensure
    runtime.exec("ROLLBACK") if runtime.transaction_status != PG::PQTRANS_IDLE
    database.execute(<<~SQL) if authorization
      UPDATE public.users
      SET locked_at = NULL, failed_attempts = 0,
          lock_version = lock_version + 1, updated_at = clock_timestamp()
      WHERE id = '#{authorization.fetch(:actor_id)}'::uuid
    SQL
  end

  def expect_fabricated_catalog_append_rejected(runtime, references:, authorization:)
    event_id = SecureRandom.uuid
    target_id = SecureRandom.uuid
    metadata = PG::Connection.escape_string(JSON.generate(
      "operation" => "category_create",
      "brand_reference" => references.fetch(:brand_id),
      "branch_reference" => "none",
      "capability" => "catalog.category.manage",
      "assurance_reference" => authorization.fetch(:assurance_id),
      "role_assignment_reference" => authorization.fetch(:role_assignment_id),
      "mutation_attempt_id" => event_id,
      "before_state" => "null",
      "before_state_digest" => Digest::SHA256.hexdigest("null"),
      "after_state" => "{}",
      "after_state_digest" => Digest::SHA256.hexdigest("{}"),
      "reason" => "fabricated"
    ))
    expect_sqlstate(
      runtime,
      <<~SQL,
        SELECT * FROM public.audit_evidence_append_organization_event(
          '#{event_id}'::uuid, '#{references.fetch(:organization_id)}'::uuid,
          'b4000000-0000-4000-8000-000000000101'::uuid, 'security_critical'::varchar,
          'catalog.commercial_administration'::varchar, 'catalog.fabricated/#{event_id}'::varchar,
          'catalog.category.changed'::varchar, 2::smallint, now(),
          '#{authorization.fetch(:actor_id)}'::uuid, '#{authorization.fetch(:session_id)}'::uuid,
          '#{authorization.fetch(:correlation_id)}'::uuid, NULL::uuid,
          'catalog.category'::varchar, '#{target_id}'::uuid, 'succeeded'::varchar,
          '#{metadata}'::jsonb
        )
      SQL
      "42501"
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
      fabricated_catalog_event = append_override.empty? && (
        event_override.any? || event_organization_id != references.fetch(:organization_id) ||
          !event_target_id.nil?
      )
      if fabricated_catalog_event
        expect_sqlstate(runtime, append_sql, "42501")
      elsif append_override.empty?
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
          $4::uuid, $5::uuid, $6::uuid, $7::uuid, $8::uuid, NULL::uuid, NULL::varchar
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

  def prepare_pos2d_runtime_fixture(database, references:, catalog:, authorization:)
    now = Time.now.utc
    current_price_id = SecureRandom.uuid
    current_publication_reference = SecureRandom.uuid
    historical_price_id = SecureRandom.uuid
    historical_publication_reference = SecureRandom.uuid
    current_evidence = catalog_price_creation_evidence(
      id: current_price_id,
      organization_id: references.fetch(:organization_id),
      brand_id: references.fetch(:brand_id),
      branch_id: references.fetch(:branch_id),
      variant_id: catalog.fetch(:variant_id),
      actor_id: authorization.fetch(:actor_id),
      amount_minor: 25_000,
      effective_from: now - 1.hour,
      effective_until: now + 12.hours
    )
    historical_evidence = catalog_price_creation_evidence(
      id: historical_price_id,
      organization_id: references.fetch(:organization_id),
      brand_id: references.fetch(:brand_id),
      branch_id: references.fetch(:branch_id),
      variant_id: catalog.fetch(:variant_id),
      actor_id: authorization.fetch(:actor_id),
      amount_minor: 22_000,
      effective_from: now - 2.days,
      effective_until: now - 2.hours
    )
    second_branch_id = SecureRandom.uuid
    legacy_order_id = SecureRandom.uuid
    historical_order_id = SecureRandom.uuid
    historical_item_id = SecureRandom.uuid
    concurrent_order_id = SecureRandom.uuid
    concurrent_item_id = SecureRandom.uuid
    concurrent_target_order_id = SecureRandom.uuid
    cross_branch_order_id = SecureRandom.uuid

    database.execute(<<~SQL)
      UPDATE public.products
      SET lifecycle_status = 'active', updated_at = now()
      WHERE id = '#{catalog.fetch(:product_id)}'::uuid;
      UPDATE public.product_variants
      SET lifecycle_status = 'active', is_default = true, updated_at = now()
      WHERE id = '#{catalog.fetch(:variant_id)}'::uuid;
      UPDATE public.catalog_branch_assortments
      SET included = true, available = true, updated_at = now()
      WHERE branch_id = '#{references.fetch(:branch_id)}'::uuid
        AND variant_id = '#{catalog.fetch(:variant_id)}'::uuid;
      UPDATE public.catalog_branch_menus
      SET publication_status = 'published', published_at = now(),
          publication_revision = publication_revision + 1, updated_at = now()
      WHERE branch_id = '#{references.fetch(:branch_id)}'::uuid;

      INSERT INTO public.catalog_price_versions (
        id, organization_id, brand_id, branch_id, variant_id, created_by_actor_id,
        creation_request_id, amount_minor, currency_code, lifecycle_status,
        effective_from, effective_until, submitted_at, published_at,
        publication_decision_reference, creation_request_fingerprint,
        creation_result, lock_version, created_at, updated_at
      ) VALUES
      (
        '#{current_price_id}', '#{references.fetch(:organization_id)}',
        '#{references.fetch(:brand_id)}', '#{references.fetch(:branch_id)}',
        '#{catalog.fetch(:variant_id)}', '#{authorization.fetch(:actor_id)}',
        '#{current_evidence.fetch(:request_id)}', 25000, 'VND', 'published',
        '#{current_evidence.fetch(:effective_from)}'::timestamptz,
        '#{current_evidence.fetch(:effective_until)}'::timestamptz,
        now(), now(), '#{current_publication_reference}',
        '#{current_evidence.fetch(:fingerprint)}',
        '#{current_evidence.fetch(:creation_result)}'::jsonb, 0, now(), now()
      ),
      (
        '#{historical_price_id}', '#{references.fetch(:organization_id)}',
        '#{references.fetch(:brand_id)}', '#{references.fetch(:branch_id)}',
        '#{catalog.fetch(:variant_id)}', '#{authorization.fetch(:actor_id)}',
        '#{historical_evidence.fetch(:request_id)}', 22000, 'VND', 'published',
        '#{historical_evidence.fetch(:effective_from)}'::timestamptz,
        '#{historical_evidence.fetch(:effective_until)}'::timestamptz,
        now(), now(), '#{historical_publication_reference}',
        '#{historical_evidence.fetch(:fingerprint)}',
        '#{historical_evidence.fetch(:creation_result)}'::jsonb, 0, now(), now()
      );

      INSERT INTO public.branches (
        id, brand_id, organization_id, name, timezone_name, lock_version, created_at, updated_at
      ) VALUES (
        '#{second_branch_id}', '#{references.fetch(:brand_id)}',
        '#{references.fetch(:organization_id)}',
        'POS 2D Security Branch', 'UTC', 0, now(), now()
      );

      INSERT INTO public.orders (
        id, branch_id, created_by_actor_id, order_number, channel, status,
        total_amount, currency_code, creation_idempotency_key,
        creation_request_fingerprint, commercial_schema_version, created_at, updated_at
      ) VALUES
      (
        '#{legacy_order_id}', '#{references.fetch(:branch_id)}',
        '#{authorization.fetch(:actor_id)}', 'AF-LEGACY-READ', 'takeaway', 'draft',
        777, 'VND', 'legacy-order-read-proof', repeat('1', 64), 1, now(), now()
      ),
      (
        '#{concurrent_target_order_id}', '#{references.fetch(:branch_id)}',
        '#{authorization.fetch(:actor_id)}', 'AF-CONCURRENT-TARGET', 'takeaway', 'draft',
        0, 'VND', 'concurrent-target-proof', repeat('2', 64), 2, now(), now()
      ),
      (
        '#{cross_branch_order_id}', '#{second_branch_id}',
        '#{authorization.fetch(:actor_id)}', 'AF-CROSS-BRANCH', 'takeaway', 'draft',
        0, 'VND', 'cross-branch-proof', repeat('3', 64), 2, now(), now()
      );
    SQL

    menu_revision = Integer(database.query_value(<<~SQL))
      SELECT publication_revision
      FROM public.catalog_branch_menus
      WHERE branch_id = '#{references.fetch(:branch_id)}'::uuid
    SQL
    current_terms = pos2d_terms(
      references:, catalog:, price_id: current_price_id,
      publication_reference: current_publication_reference,
      amount: 25_000, menu_revision:
    )
    historical_terms = pos2d_terms(
      references:, catalog:, price_id: historical_price_id,
      publication_reference: historical_publication_reference,
      amount: 22_000, menu_revision:
    )
    historical_quote_at = now - 3.hours
    current_quote_at = now - 1.minute

    database.execute(<<~SQL)
      BEGIN;
      #{owner_order_insert_sql(
        id: historical_order_id, branch_id: references.fetch(:branch_id),
        actor_id: authorization.fetch(:actor_id), number: "AF-HISTORICAL-TERMS", total: 22_000
      )}
      #{owner_item_insert_sql(
        id: historical_item_id, order_id: historical_order_id,
        terms: historical_terms, quote_at: historical_quote_at, quantity: 1
      )}
      #{owner_order_insert_sql(
        id: concurrent_order_id, branch_id: references.fetch(:branch_id),
        actor_id: authorization.fetch(:actor_id), number: "AF-CONCURRENT-SOURCE", total: 25_000
      )}
      #{owner_item_insert_sql(
        id: concurrent_item_id, order_id: concurrent_order_id,
        terms: current_terms, quote_at: current_quote_at, quantity: 1
      )}
      COMMIT;
    SQL

    {
      legacy_order_id:,
      historical_order_id:,
      historical_item_id:,
      concurrent_order_id:,
      concurrent_item_id:,
      concurrent_target_order_id:,
      cross_branch_order_id:,
      second_branch_id:,
      current_terms:,
      historical_terms:
    }
  end

  def pos2d_terms(references:, catalog:, price_id:, publication_reference:, amount:, menu_revision:)
    semantic = {
      branch_id: references.fetch(:branch_id),
      category_id: catalog.fetch(:category_id),
      category_name: "Security",
      product_id: catalog.fetch(:product_id),
      product_name: "Security Product",
      variant_id: catalog.fetch(:variant_id),
      variant_name: "Security Variant",
      modifier_snapshot: [],
      price_version_id: price_id,
      publication_decision_reference: publication_reference,
      unit_price_amount: amount,
      currency_code: "VND",
      menu_revision:
    }
    semantic.merge(evidence_fingerprint: Digest::SHA256.hexdigest(JSON.generate(semantic)))
  end

  def owner_order_insert_sql(id:, branch_id:, actor_id:, number:, total:)
    <<~SQL
      INSERT INTO public.orders (
        id, branch_id, created_by_actor_id, order_number, channel, status,
        total_amount, currency_code, creation_idempotency_key,
        creation_request_fingerprint, commercial_schema_version, created_at, updated_at
      ) VALUES (
        '#{id}', '#{branch_id}', '#{actor_id}', '#{number}', 'takeaway', 'draft',
        #{total}, 'VND', '#{number.downcase}-proof', repeat('4', 64), 2, now(), now()
      );
    SQL
  end

  def owner_item_insert_sql(id:, order_id:, terms:, quote_at:, quantity:)
    <<~SQL
      INSERT INTO public.order_items (
        id, order_id, category_id, category_name_snapshot, product_id,
        product_name_snapshot, variant_id, variant_name_snapshot, modifier_snapshot,
        price_version_id, publication_decision_reference, unit_price_amount, quantity,
        line_total_amount, currency_code, menu_revision, quote_evaluated_at,
        quote_accepted_at, quote_evidence_fingerprint, created_at, updated_at
      ) VALUES (
        '#{id}', '#{order_id}', '#{terms.fetch(:category_id)}', 'Security',
        '#{terms.fetch(:product_id)}', 'Security Product', '#{terms.fetch(:variant_id)}',
        'Security Variant', '[]'::jsonb, '#{terms.fetch(:price_version_id)}',
        '#{terms.fetch(:publication_decision_reference)}', #{terms.fetch(:unit_price_amount)},
        #{quantity}, #{terms.fetch(:unit_price_amount) * quantity}, 'VND',
        #{terms.fetch(:menu_revision)}, '#{quote_at.utc.iso8601(6)}'::timestamptz,
        '#{quote_at.utc.iso8601(6)}'::timestamptz,
        '#{terms.fetch(:evidence_fingerprint)}', now(), now()
      );
    SQL
  end

  def exercise_pos2d_runtime_integrity(
    database, username, password, references:, authorization:, fixture:
  )
    source_order_id = nil
    with_runtime_login(database, username, password) do |runtime|
      legacy = runtime.exec_params(
        "SELECT commercial_schema_version, total_amount FROM public.orders WHERE id = $1::uuid",
        [ fixture.fetch(:legacy_order_id) ]
      ).first
      expect(legacy).to include("commercial_schema_version" => "1", "total_amount" => "777")

      rejected_legacy_id = SecureRandom.uuid
      rejected_legacy_key = "runtime-legacy-reject-#{rejected_legacy_id}"
      expect_transaction_sqlstate(runtime, "42501") do
        open_runtime_order_transition(
          runtime, references:, authorization:, operation: "draft_create",
          branch_id: references.fetch(:branch_id), order_id: rejected_legacy_id, item_id: nil,
          idempotency_key: rejected_legacy_key, request_fingerprint: "5" * 64,
          capability: "pos.orders.create",
          assurance_id: authorization.fetch(:order_create_assurance_id)
        )
        runtime.exec(runtime_order_insert_sql(
          id: rejected_legacy_id, branch_id: references.fetch(:branch_id),
          actor_id: authorization.fetch(:actor_id), number: "AF-RUNTIME-LEGACY-REJECT",
          schema_version: 1, idempotency_key: rejected_legacy_key
        ))
      end
      expect_sqlstate(
        runtime,
        "UPDATE public.orders SET commercial_schema_version = 1 " \
          "WHERE id = '#{fixture.fetch(:historical_order_id)}'::uuid",
        "23514"
      )
      expect_sqlstate(
        runtime,
        "UPDATE public.orders SET commercial_schema_version = 1, total_amount = 0 " \
          "WHERE id = '#{fixture.fetch(:historical_order_id)}'::uuid",
        "23514"
      )

      source_order_id = SecureRandom.uuid
      target_order_id = SecureRandom.uuid
      removal_order_id = SecureRandom.uuid
      expect_sqlstate(runtime, runtime_order_insert_sql(
        id: source_order_id, branch_id: references.fetch(:branch_id),
        actor_id: authorization.fetch(:actor_id), number: "AF-RUNTIME-SOURCE"
      ), "42501")
      perform_runtime_order_creation(
        runtime, references:, authorization:, order_id: source_order_id,
        number: "AF-RUNTIME-SOURCE"
      )
      perform_runtime_order_creation(
        runtime, references:, authorization:, order_id: target_order_id,
        number: "AF-RUNTIME-TARGET"
      )
      perform_runtime_order_creation(
        runtime, references:, authorization:, order_id: removal_order_id,
        number: "AF-RUNTIME-REMOVAL"
      )

      conflicting_creation_id = SecureRandom.uuid
      target_creation_key = "af-runtime-target-#{target_order_id}"
      expect_transaction_sqlstate(runtime, "42501") do
        open_runtime_order_transition(
          runtime, references:, authorization:, operation: "draft_create",
          branch_id: references.fetch(:branch_id), order_id: conflicting_creation_id,
          item_id: nil, idempotency_key: target_creation_key,
          request_fingerprint: "5" * 64, capability: "pos.orders.create",
          assurance_id: authorization.fetch(:order_create_assurance_id)
        )
        runtime.exec(<<~SQL)
          #{runtime_order_insert_sql(
            id: conflicting_creation_id, branch_id: references.fetch(:branch_id),
            actor_id: authorization.fetch(:actor_id), number: "AF-RUNTIME-UPSERT",
            idempotency_key: target_creation_key
          ).sub(/;\s*\z/, "")}
          ON CONFLICT (branch_id, creation_idempotency_key)
          DO UPDATE SET id = EXCLUDED.id, updated_at = now()
        SQL
      end
      expect_sqlstate(
        runtime,
        "UPDATE public.orders SET id = '#{SecureRandom.uuid}'::uuid " \
          "WHERE id = '#{target_order_id}'::uuid",
        "42501"
      )

      unaudited_order_id = SecureRandom.uuid
      unaudited_key = "runtime-unaudited-create-#{unaudited_order_id}"
      expect_transaction_sqlstate(runtime, "42501") do
        open_runtime_order_transition(
          runtime, references:, authorization:, operation: "draft_create",
          branch_id: references.fetch(:branch_id), order_id: unaudited_order_id, item_id: nil,
          idempotency_key: unaudited_key, request_fingerprint: "5" * 64,
          capability: "pos.orders.create",
          assurance_id: authorization.fetch(:order_create_assurance_id)
        )
        runtime.exec(runtime_order_insert_sql(
          id: unaudited_order_id, branch_id: references.fetch(:branch_id),
          actor_id: authorization.fetch(:actor_id), number: "AF-RUNTIME-UNAUDITED",
          idempotency_key: unaudited_key
        ))
      end

      expect_transaction_sqlstate(runtime, "23514") do
        runtime.exec_params(
          "UPDATE public.orders SET total_amount = 1 WHERE id = $1::uuid",
          [ target_order_id ]
        )
      end

      source_item_id = SecureRandom.uuid
      runtime_add_item!(
        runtime, references:, authorization:,
        order_id: source_order_id, item_id: source_item_id,
        terms: fixture.fetch(:current_terms), quantity: 1
      )
      expect do
        runtime.exec_params(
          "SELECT order_id::text FROM public.order_item_ownerships WHERE order_item_id = $1::uuid",
          [ source_item_id ]
        )
      end.to raise_error(PG::InsufficientPrivilege)
      expect(database.query_value(<<~SQL)).to eq(source_order_id)
        SELECT order_id::text FROM public.order_item_ownerships
        WHERE order_item_id = '#{source_item_id}'::uuid
      SQL

      unaudited_item_id = SecureRandom.uuid
      expect_transaction_sqlstate(runtime, "42501") do
        open_runtime_order_transition(
          runtime, references:, authorization:, operation: "item_add",
          branch_id: references.fetch(:branch_id), order_id: target_order_id,
          item_id: unaudited_item_id, idempotency_key: "runtime-unaudited-item-add",
          request_fingerprint: "a" * 64
        )
        runtime.exec(runtime_item_insert_sql(
          id: unaudited_item_id, order_id: target_order_id,
          terms: fixture.fetch(:current_terms), quote_at: Time.now.utc, quantity: 1
        ))
        runtime.exec_params(<<~SQL, [ target_order_id ])
          UPDATE public.orders
          SET total_amount = (
                SELECT sum(line_total_amount) FROM public.order_items WHERE order_id = $1::uuid
              ),
              lock_version = lock_version + 1,
              updated_at = now()
          WHERE id = $1::uuid
        SQL
      end
      expect(database.query_value(<<~SQL)).to eq("0")
        SELECT count(*) FROM public.order_item_ownerships
        WHERE order_item_id = '#{unaudited_item_id}'::uuid
      SQL

      expect_sqlstate(
        runtime,
        <<~SQL,
          UPDATE public.orders
          SET status = 'confirmed', confirmed_at = now(),
              payment_expires_at = now() + interval '5 minutes',
              confirmation_idempotency_key = 'runtime-direct-confirmation',
              confirmation_request_fingerprint = repeat('a', 64),
              lock_version = lock_version + 1,
              updated_at = now()
          WHERE id = '#{source_order_id}'::uuid
        SQL
        "42501"
      )

      confirmed_order_id = SecureRandom.uuid
      confirmed_item_id = SecureRandom.uuid
      perform_runtime_order_creation(
        runtime, references:, authorization:, order_id: confirmed_order_id,
        number: "AF-RUNTIME-CONFIRM"
      )
      runtime_add_item!(
        runtime, references:, authorization:, order_id: confirmed_order_id,
        item_id: confirmed_item_id, terms: fixture.fetch(:current_terms), quantity: 1
      )
      expect_runtime_order_confirmation_rejected(
        runtime, "42501", references:, authorization:, order_id: confirmed_order_id,
        idempotency_key: "runtime-confirmation-without-version-proof",
        advance_order_version: false
      )
      perform_runtime_order_confirmation(
        runtime, references:, authorization:, order_id: confirmed_order_id,
        idempotency_key: "runtime-confirmation-proof"
      )
      confirmed_result = runtime.exec_params(<<~SQL, [ confirmed_order_id ]).first
        SELECT orders.status, payments.target_amount, payments.currency_code
        FROM public.orders
        JOIN public.payments ON payments.order_id = orders.id
        WHERE orders.id = $1::uuid
      SQL
      expect(confirmed_result).to include(
        "status" => "confirmed", "target_amount" => fixture.fetch(:current_terms).fetch(:unit_price_amount).to_s,
        "currency_code" => "VND"
      )

      forged_item_id = SecureRandom.uuid
      expect_transaction_sqlstate(runtime, "42501") do
        open_runtime_order_transition(
          runtime, references:, authorization:, operation: "item_add",
          branch_id: references.fetch(:branch_id), order_id: target_order_id,
          item_id: forged_item_id, idempotency_key: "runtime-forged-item-terms",
          request_fingerprint: "7" * 64
        )
        runtime.exec(runtime_item_insert_sql(
          id: forged_item_id, order_id: target_order_id,
          terms: fixture.fetch(:current_terms).merge(evidence_fingerprint: "f" * 64),
          quote_at: Time.now.utc, quantity: 1
        ))
      end
      expect(database.query_value(<<~SQL)).to eq("0")
        SELECT count(*) FROM public.order_item_ownerships
        WHERE order_item_id = '#{forged_item_id}'::uuid
      SQL

      stale_item_id = SecureRandom.uuid
      expect_transaction_sqlstate(runtime, "42501") do
        open_runtime_order_transition(
          runtime, references:, authorization:, operation: "item_add",
          branch_id: references.fetch(:branch_id), order_id: target_order_id,
          item_id: stale_item_id, idempotency_key: "runtime-stale-item-terms",
          request_fingerprint: "8" * 64
        )
        runtime.exec(runtime_item_insert_sql(
          id: stale_item_id, order_id: target_order_id,
          terms: fixture.fetch(:historical_terms),
          quote_at: Time.now.utc, quantity: 1
        ))
      end
      expect(database.query_value(<<~SQL)).to eq("0")
        SELECT count(*) FROM public.order_item_ownerships
        WHERE order_item_id = '#{stale_item_id}'::uuid
      SQL

      expect_sqlstate(
        runtime,
        "UPDATE public.order_items SET order_id = '#{target_order_id}'::uuid " \
          "WHERE id = '#{source_item_id}'::uuid",
        "23514"
      )
      expect_sqlstate(
        runtime,
        "UPDATE public.order_items SET quantity = 2, line_total_amount = 50000 " \
          "WHERE id = '#{source_item_id}'::uuid",
        "42501"
      )
      expect_transaction_sqlstate(runtime, "23514") do
        runtime.exec_params(
          "UPDATE public.orders SET total_amount = 50000 WHERE id = $1::uuid",
          [ source_order_id ]
        )
      end

      expect_sqlstate(
        runtime,
        "DELETE FROM public.order_items WHERE id = '#{source_item_id}'::uuid",
        "42501"
      )
      expect(runtime.exec_params(
        "SELECT order_id::text FROM public.order_items WHERE id = $1::uuid", [ source_item_id ]
      ).first.fetch("order_id")).to eq(source_order_id)

      removable_item_id = SecureRandom.uuid
      runtime_add_item!(
        runtime, references:, authorization:,
        order_id: removal_order_id, item_id: removable_item_id,
        terms: fixture.fetch(:current_terms), quantity: 1
      )
      expect_sqlstate(
        runtime,
        "DELETE FROM public.order_items WHERE id = '#{removable_item_id}'::uuid",
        "42501"
      )
      perform_runtime_item_removal(
        runtime, references:, authorization:, order_id: removal_order_id,
        item_id: removable_item_id, idempotency_key: "runtime-removal-rollback",
        rollback_after_completion: true
      )
      expect(runtime.exec_params(
        "SELECT count(*) FROM public.order_items WHERE id = $1::uuid", [ removable_item_id ]
      ).getvalue(0, 0)).to eq("1")
      expect(database.query_value(<<~SQL)).to eq("0")
        SELECT count(*) FROM public.order_item_ownerships
        WHERE order_item_id = '#{removable_item_id}'::uuid AND retired_at IS NOT NULL
      SQL
      perform_runtime_item_removal(
        runtime, references:, authorization:, order_id: removal_order_id,
        item_id: removable_item_id, idempotency_key: "runtime-removal-commit"
      )
      expect(database.query_value(<<~SQL)).to eq("1")
        SELECT count(*) FROM public.order_item_ownerships
        WHERE order_item_id = '#{removable_item_id}'::uuid AND retired_at IS NOT NULL
      SQL
      expect_transaction_sqlstate(runtime, "42501") do
        open_runtime_order_transition(
          runtime, references:, authorization:, operation: "item_add",
          branch_id: references.fetch(:branch_id), order_id: target_order_id,
          item_id: removable_item_id, idempotency_key: "runtime-reuse-retired-item",
          request_fingerprint: "9" * 64
        )
      end

      expect_sqlstate(runtime, "INSERT INTO public.order_repricing_acceptances DEFAULT VALUES", "42501")
      expect_sqlstate(runtime, "SELECT * FROM public.order_commercial_transition_contexts", "42501")
      expect_sqlstate(
        runtime,
        "SELECT public.audit_evidence_order_transition_receipt_matches(" \
          "NULL::uuid, NULL::uuid, NULL::uuid, NULL::uuid, NULL::uuid, NULL::uuid, NULL::uuid, " \
          "NULL::varchar, NULL::varchar, NULL::varchar, NULL::uuid, NULL::uuid, NULL::uuid, " \
          "NULL::varchar, '{}'::jsonb, '{}'::jsonb, 0::bigint)",
        "42501"
      )

      expect_order_transition_open_rejected(
        runtime, references:, authorization:,
        order_id: target_order_id, item_id: source_item_id,
        branch_id: references.fetch(:branch_id)
      )
      expect_order_transition_open_rejected(
        runtime, references:, authorization:,
        order_id: fixture.fetch(:cross_branch_order_id), item_id: nil,
        branch_id: references.fetch(:branch_id)
      )

      first = perform_runtime_quantity_transition(
        runtime, references:, authorization:, order_id: source_order_id,
        item_id: source_item_id, quantity: 2,
        idempotency_key: "runtime-quantity-first-proof",
        receipt_occurred_at: Time.utc(2099, 1, 1)
      )
      database_times = runtime.exec_params(<<~SQL, [ first.fetch(:receipt_id) ]).first
        SELECT receipts.occurred_at, acceptances.accepted_at
        FROM public.order_operation_receipts AS receipts
        JOIN public.order_repricing_acceptances AS acceptances
          ON acceptances.operation_receipt_id = receipts.id
        WHERE receipts.id = $1::uuid
      SQL
      receipt_time = Time.parse(database_times.fetch("occurred_at"))
      acceptance_time = Time.parse(database_times.fetch("accepted_at"))
      expect(receipt_time).to be < Time.utc(2098, 1, 1)
      expect(acceptance_time).to be_between(receipt_time, receipt_time + 5).inclusive
      expect_transaction_sqlstate(runtime, "42501") do
        runtime.exec_params(
          "SELECT public.order_complete_commercial_transition($1::uuid, $2::uuid)",
          [ first.fetch(:context_id), first.fetch(:event_id) ]
        )
      end

      expect_runtime_quantity_transition_rejected(
        runtime, "42501", references:, authorization:, order_id: source_order_id,
        item_id: source_item_id, quantity: 3,
        idempotency_key: "runtime-forged-before-proof",
        metadata_before_state: { "item_id" => SecureRandom.uuid }
      )
      expect_runtime_quantity_transition_rejected(
        runtime, "42501", references:, authorization:, order_id: source_order_id,
        item_id: source_item_id, quantity: 3,
        idempotency_key: "runtime-forged-actor-proof",
        audit_actor: authorization.fetch(:second_owner)
      )
      expect_runtime_quantity_transition_rejected(
        runtime, "42501", references:, authorization:, order_id: source_order_id,
        item_id: source_item_id, quantity: 3,
        idempotency_key: "runtime-forged-receipt-proof",
        receipt_actor_id: authorization.fetch(:second_owner).fetch(:actor_id)
      )
      expect_runtime_quantity_transition_rejected(
        runtime, "42501", references:, authorization:, order_id: source_order_id,
        item_id: source_item_id, quantity: 3,
        idempotency_key: "runtime-forged-receipt-version-proof",
        receipt_order_version: 999_999
      )
      expect_runtime_quantity_transition_rejected(
        runtime, "42501", references:, authorization:, order_id: source_order_id,
        item_id: source_item_id, quantity: 3,
        idempotency_key: "runtime-forged-receipt-metadata-proof",
        receipt_metadata: { "fabricated" => true }
      )
      expect_runtime_quantity_transition_rejected(
        runtime, "42501", references:, authorization:, order_id: source_order_id,
        item_id: source_item_id, quantity: 3,
        idempotency_key: "runtime-missing-version-advance-proof",
        advance_order_version: false
      )
      expect_runtime_quantity_transition_rejected(
        runtime, "42501", references:, authorization:, order_id: source_order_id,
        item_id: source_item_id, quantity: 3,
        idempotency_key: "runtime-post-completion-version-tamper-proof",
        after_completion: -> {
          runtime.exec_params(
            "UPDATE public.orders SET lock_version = lock_version + 1 WHERE id = $1::uuid",
            [ source_order_id ]
          )
        }
      )

      rollback_key = "runtime-rollback-retry-proof"
      perform_runtime_quantity_transition(
        runtime, references:, authorization:, order_id: source_order_id,
        item_id: source_item_id, quantity: 3, idempotency_key: rollback_key,
        rollback_before_completion: true
      )
      expect(runtime.exec_params(
        "SELECT quantity FROM public.order_items WHERE id = $1::uuid", [ source_item_id ]
      ).first.fetch("quantity")).to eq("2")
      perform_runtime_quantity_transition(
        runtime, references:, authorization:, order_id: source_order_id,
        item_id: source_item_id, quantity: 3, idempotency_key: rollback_key
      )
      perform_runtime_reprice_transition(
        runtime, references:, authorization:,
        order_id: fixture.fetch(:historical_order_id),
        item_id: fixture.fetch(:historical_item_id),
        terms: fixture.fetch(:current_terms),
        idempotency_key: "runtime-explicit-reprice-proof"
      )

      expect(runtime.exec_params(<<~SQL, [ source_item_id ]).column_values(0)).to eq(%w[1 2])
        SELECT acceptance_sequence::text
        FROM public.order_repricing_acceptances
        WHERE order_item_id = $1::uuid
        ORDER BY acceptance_sequence
      SQL
      expect(runtime.exec_params(<<~SQL, [ fixture.fetch(:historical_item_id) ]).getvalue(0, 0)).to eq("1")
        SELECT count(*) FROM public.order_repricing_acceptances
        WHERE order_item_id = $1::uuid
      SQL
    ensure
      runtime.exec("ROLLBACK") if runtime.transaction_status != PG::PQTRANS_IDLE
    end
    expect(database.query_value(<<~SQL)).to eq("5")
      SELECT count(*) FROM public.organization_audit_events
      WHERE target_id IN ('#{source_order_id}'::uuid, '#{fixture.fetch(:historical_order_id)}'::uuid)
        AND producer_key = 'orders.pos_operations'
    SQL
  end

  def runtime_order_insert_sql(
    id:, branch_id:, actor_id:, number:, schema_version: 2,
    idempotency_key: "#{number.downcase}-#{id}", request_fingerprint: "5" * 64
  )
    <<~SQL
      INSERT INTO public.orders (
        id, branch_id, created_by_actor_id, order_number, channel, status,
        total_amount, currency_code, creation_idempotency_key,
        creation_request_fingerprint, commercial_schema_version, created_at, updated_at
      ) VALUES (
        '#{id}', '#{branch_id}', '#{actor_id}', '#{number}', 'takeaway', 'draft',
        0, 'VND', '#{idempotency_key}', '#{request_fingerprint}', #{schema_version}, now(), now()
      )
    SQL
  end

  def perform_runtime_order_creation(
    runtime, references:, authorization:, order_id:, number:, rollback_before_completion: false
  )
    idempotency_key = "#{number.downcase}-#{order_id}"
    request_fingerprint = "5" * 64
    event_id = SecureRandom.uuid
    state = {
      "status" => "draft", "total_amount" => 0, "currency_code" => "VND",
      "order_version" => 0, "item_count" => 0
    }

    runtime.exec("BEGIN")
    context_id = open_runtime_order_transition(
      runtime, references:, authorization:, operation: "draft_create",
      branch_id: references.fetch(:branch_id), order_id:, item_id: nil,
      idempotency_key:, request_fingerprint:, capability: "pos.orders.create",
      assurance_id: authorization.fetch(:order_create_assurance_id)
    )
    runtime.exec(runtime_order_insert_sql(
      id: order_id, branch_id: references.fetch(:branch_id),
      actor_id: authorization.fetch(:actor_id), number:, idempotency_key:, request_fingerprint:
    ))
    receipt_id = SecureRandom.uuid
    insert_runtime_order_receipt(
      runtime, id: receipt_id, branch_id: references.fetch(:branch_id), order_id:,
      operation: "draft_create", idempotency_key:, request_fingerprint:,
      order_version: 0, item_id: nil, actor_id: authorization.fetch(:actor_id)
    )
    append_runtime_order_event(
      runtime, references:, authorization:, event_id:, operation: "draft_create",
      event_type: "orders.order.created",
      registration_id: "c4000000-0000-4000-8000-000000000201",
      order_id:, idempotency_key:, before_state: nil, after_state: state,
      capability: "pos.orders.create",
      assurance_id: authorization.fetch(:order_create_assurance_id)
    )
    if rollback_before_completion
      runtime.exec("ROLLBACK")
    else
      runtime.exec_params(
        "SELECT public.order_complete_commercial_transition($1::uuid, $2::uuid)",
        [ context_id, event_id ]
      )
      runtime.exec("COMMIT")
    end
    { context_id:, event_id:, receipt_id: }
  ensure
    runtime.exec("ROLLBACK") if runtime.transaction_status != PG::PQTRANS_IDLE
  end

  def runtime_item_insert_sql(id:, order_id:, terms:, quote_at:, quantity:)
    owner_item_insert_sql(
      id:, order_id:, terms:, quote_at:, quantity:
    ).sub(/;\s*\z/, "")
  end

  def runtime_add_item!(
    runtime, references:, authorization:, order_id:, item_id:, terms:, quantity:,
    idempotency_key: "runtime-item-add-#{item_id}"
  )
    request_fingerprint = Digest::SHA256.hexdigest("#{idempotency_key}/#{item_id}/#{quantity}")
    receipt_id = SecureRandom.uuid
    event_id = SecureRandom.uuid
    runtime.exec("BEGIN")
    context_id = open_runtime_order_transition(
      runtime, references:, authorization:, operation: "item_add",
      branch_id: references.fetch(:branch_id), order_id:, item_id:,
      idempotency_key:, request_fingerprint:
    )
    runtime.exec(runtime_item_insert_sql(
      id: item_id, order_id:, terms:, quote_at: Time.now.utc - 1.second, quantity:
    ))
    item_state = runtime_item_state(runtime.exec_params(
      "SELECT * FROM public.order_items WHERE id = $1::uuid", [ item_id ]
    ).first)
    order_version = runtime.exec_params(<<~SQL, [ order_id ]).first.fetch("lock_version")
      UPDATE public.orders
      SET total_amount = (
            SELECT COALESCE(sum(line_total_amount), 0)
            FROM public.order_items WHERE order_id = $1::uuid
          ),
          lock_version = lock_version + 1,
          updated_at = now()
      WHERE id = $1::uuid
      RETURNING lock_version
    SQL
    insert_runtime_order_receipt(
      runtime, id: receipt_id, branch_id: references.fetch(:branch_id), order_id:,
      operation: "item_add", idempotency_key:, request_fingerprint:,
      order_version:, item_id:, actor_id: authorization.fetch(:actor_id)
    )
    append_runtime_order_event(
      runtime, references:, authorization:, event_id:, operation: "item_add",
      event_type: "orders.order.item_added",
      registration_id: "c4000000-0000-4000-8000-000000000202",
      order_id:, idempotency_key:, before_state: nil, after_state: item_state
    )
    runtime.exec_params(
      "SELECT public.order_complete_commercial_transition($1::uuid, $2::uuid)",
      [ context_id, event_id ]
    )
    runtime.exec("COMMIT")
  ensure
    runtime.exec("ROLLBACK") if runtime.transaction_status != PG::PQTRANS_IDLE
  end

  def perform_runtime_item_removal(
    runtime, references:, authorization:, order_id:, item_id:, idempotency_key:,
    rollback_after_completion: false
  )
    before_state = runtime_item_state(runtime.exec_params(
      "SELECT * FROM public.order_items WHERE id = $1::uuid", [ item_id ]
    ).first)
    request_fingerprint = Digest::SHA256.hexdigest("#{idempotency_key}/#{item_id}")
    receipt_id = SecureRandom.uuid
    event_id = SecureRandom.uuid

    runtime.exec("BEGIN")
    context_id = open_runtime_order_transition(
      runtime, references:, authorization:, operation: "item_remove",
      branch_id: references.fetch(:branch_id), order_id:, item_id:,
      idempotency_key:, request_fingerprint:
    )
    runtime.exec_params("DELETE FROM public.order_items WHERE id = $1::uuid", [ item_id ])
    order_version = runtime.exec_params(<<~SQL, [ order_id ]).first.fetch("lock_version")
      UPDATE public.orders
      SET total_amount = (
            SELECT COALESCE(sum(line_total_amount), 0)
            FROM public.order_items WHERE order_id = $1::uuid
          ),
          lock_version = lock_version + 1,
          updated_at = now()
      WHERE id = $1::uuid
      RETURNING lock_version
    SQL
    insert_runtime_order_receipt(
      runtime, id: receipt_id, branch_id: references.fetch(:branch_id), order_id:,
      operation: "item_remove", idempotency_key:, request_fingerprint:,
      order_version:, item_id:, actor_id: authorization.fetch(:actor_id)
    )
    append_runtime_order_event(
      runtime, references:, authorization:, event_id:, operation: "item_remove",
      event_type: "orders.order.item_removed",
      registration_id: "c4000000-0000-4000-8000-000000000204",
      order_id:, idempotency_key:, before_state:, after_state: nil
    )
    runtime.exec_params(
      "SELECT public.order_complete_commercial_transition($1::uuid, $2::uuid)",
      [ context_id, event_id ]
    )
    runtime.exec(rollback_after_completion ? "ROLLBACK" : "COMMIT")
  ensure
    runtime.exec("ROLLBACK") if runtime.transaction_status != PG::PQTRANS_IDLE
  end

  def perform_runtime_order_confirmation(
    runtime, references:, authorization:, order_id:, idempotency_key:,
    advance_order_version: true
  )
    order_row = runtime.exec_params(
      "SELECT * FROM public.orders WHERE id = $1::uuid", [ order_id ]
    ).first
    item_count = Integer(runtime.exec_params(
      "SELECT count(*) FROM public.order_items WHERE order_id = $1::uuid", [ order_id ]
    ).getvalue(0, 0))
    request_fingerprint = Digest::SHA256.hexdigest("#{idempotency_key}/#{order_id}/#{order_row.fetch('lock_version')}")
    event_id = SecureRandom.uuid
    before_state = {
      "status" => order_row.fetch("status"),
      "total_amount" => Integer(order_row.fetch("total_amount")),
      "currency_code" => order_row.fetch("currency_code"),
      "order_version" => Integer(order_row.fetch("lock_version")),
      "item_count" => item_count
    }

    runtime.exec("BEGIN")
    context_id = open_runtime_order_transition(
      runtime, references:, authorization:, operation: "confirm",
      branch_id: references.fetch(:branch_id), order_id:, item_id: nil,
      idempotency_key:, request_fingerprint:, capability: "pos.orders.confirm",
      assurance_id: authorization.fetch(:order_confirm_assurance_id)
    )
    runtime.exec_params(
      "UPDATE public.order_items SET confirmed_at = now(), updated_at = now() " \
        "WHERE order_id = $1::uuid",
      [ order_id ]
    )
    runtime.exec_params(<<~SQL, [ order_id, order_row.fetch("total_amount"), order_row.fetch("currency_code") ])
      SELECT public.payment_create_order_target(
        $1::uuid, $2::bigint, $3::varchar, clock_timestamp()
      )
    SQL
    version_assignment = advance_order_version ? ", lock_version = lock_version + 1" : ""
    confirmed_row = runtime.exec_params(<<~SQL, [ order_id, idempotency_key, request_fingerprint ]).first
      UPDATE public.orders
      SET status = 'confirmed', confirmed_at = now(),
          payment_expires_at = now() + interval '5 minutes',
          confirmation_idempotency_key = $2::varchar,
          confirmation_request_fingerprint = $3::varchar
          #{version_assignment},
          updated_at = now()
      WHERE id = $1::uuid
      RETURNING *
    SQL
    receipt_id = SecureRandom.uuid
    insert_runtime_order_receipt(
      runtime, id: receipt_id, branch_id: references.fetch(:branch_id), order_id:,
      operation: "confirm", idempotency_key:, request_fingerprint:,
      order_version: confirmed_row.fetch("lock_version"), item_id: nil,
      actor_id: authorization.fetch(:actor_id)
    )
    after_state = before_state.merge(
      "status" => "confirmed",
      "order_version" => Integer(confirmed_row.fetch("lock_version"))
    )
    append_runtime_order_event(
      runtime, references:, authorization:, event_id:, operation: "confirm",
      event_type: "orders.order.confirmed",
      registration_id: "c4000000-0000-4000-8000-000000000206",
      order_id:, idempotency_key:, before_state:, after_state:,
      capability: "pos.orders.confirm",
      assurance_id: authorization.fetch(:order_confirm_assurance_id)
    )
    runtime.exec_params(
      "SELECT public.order_complete_commercial_transition($1::uuid, $2::uuid)",
      [ context_id, event_id ]
    )
    runtime.exec("COMMIT")
  ensure
    runtime.exec("ROLLBACK") if runtime.transaction_status != PG::PQTRANS_IDLE
  end

  def expect_runtime_order_confirmation_rejected(runtime, sqlstate, **arguments)
    perform_runtime_order_confirmation(runtime, **arguments)
    raise "expected forged Order confirmation denial"
  rescue PG::Error => error
    expect(error.result.error_field(PG::Result::PG_DIAG_SQLSTATE)).to eq(sqlstate)
  ensure
    runtime.exec("ROLLBACK") if runtime.transaction_status != PG::PQTRANS_IDLE
  end

  def expect_transaction_sqlstate(runtime, expected)
    runtime.exec("BEGIN")
    yield
    runtime.exec("COMMIT")
    raise "expected PostgreSQL transaction denial"
  rescue PG::Error => error
    expect(error.result.error_field(PG::Result::PG_DIAG_SQLSTATE)).to eq(expected)
  ensure
    runtime.exec("ROLLBACK") if runtime.transaction_status != PG::PQTRANS_IDLE
  end

  def expect_order_transition_open_rejected(
    runtime, references:, authorization:, order_id:, item_id:, branch_id:
  )
    expect_transaction_sqlstate(runtime, "42501") do
      open_runtime_order_transition(
        runtime, references:, authorization:, operation: "item_update",
        branch_id:, order_id:, item_id:,
        idempotency_key: "runtime-cross-scope-proof",
        request_fingerprint: "6" * 64
      )
    end
  end

  def open_runtime_order_transition(
    runtime, references:, authorization:, operation:, branch_id:, order_id:, item_id:,
    idempotency_key:, request_fingerprint:, capability: "pos.orders.update",
    assurance_id: authorization.fetch(:order_assurance_id)
  )
    runtime.exec_params(
      <<~SQL,
        SELECT public.order_open_commercial_transition(
          $1::varchar, $2::varchar, $3::uuid, $4::uuid, $5::uuid, $6::uuid,
          $7::uuid, $8::uuid, $9::uuid, $10::varchar, $11::varchar,
          $12::uuid, $13::uuid, $14::uuid, $15::timestamptz, $16::varchar, $17::varchar
        ) AS context_id
      SQL
      [
        operation, authorization.fetch(:session_secret), references.fetch(:organization_id),
        branch_id, order_id, item_id, authorization.fetch(:actor_id),
        authorization.fetch(:session_id), authorization.fetch(:correlation_id),
        capability, "owner", authorization.fetch(:role_assignment_id), nil,
        assurance_id, Time.now.utc.iso8601(6),
        idempotency_key, request_fingerprint
      ]
    ).first.fetch("context_id")
  end

  def perform_runtime_quantity_transition(
    runtime, references:, authorization:, order_id:, item_id:, quantity:, idempotency_key:,
    metadata_before_state: nil, audit_actor: nil, receipt_actor_id: nil,
    receipt_order_version: nil, receipt_occurred_at: Time.now.utc, receipt_metadata: {},
    rollback_before_completion: false, after_item_update: nil, after_completion: nil,
    advance_order_version: true
  )
    before_row = runtime.exec_params(
      "SELECT * FROM public.order_items WHERE id = $1::uuid", [ item_id ]
    ).first
    before_state = runtime_item_state(before_row)
    after_state = before_state.merge(
      "quantity" => quantity,
      "line_total_amount" => Integer(before_row.fetch("unit_price_amount")) * quantity
    )
    request_fingerprint = Digest::SHA256.hexdigest("#{idempotency_key}/#{quantity}")
    receipt_id = SecureRandom.uuid
    event_id = SecureRandom.uuid

    runtime.exec("BEGIN")
    context_id = open_runtime_order_transition(
      runtime, references:, authorization:, operation: "item_update",
      branch_id: references.fetch(:branch_id), order_id:, item_id:,
      idempotency_key:, request_fingerprint:
    )
    runtime.exec_params(
      "UPDATE public.order_items SET quantity = $2, line_total_amount = $3, updated_at = now() " \
        "WHERE id = $1::uuid",
      [ item_id, quantity, after_state.fetch("line_total_amount") ]
    )
    after_item_update&.call
    version_assignment = advance_order_version ? ", lock_version = lock_version + 1" : ""
    order_version = runtime.exec_params(
      "UPDATE public.orders SET total_amount = $2#{version_assignment}, " \
        "updated_at = now() WHERE id = $1::uuid RETURNING lock_version",
      [ order_id, after_state.fetch("line_total_amount") ]
    ).first.fetch("lock_version")
    insert_runtime_order_receipt(
      runtime, id: receipt_id, branch_id: references.fetch(:branch_id), order_id:,
      operation: "item_update", idempotency_key:, request_fingerprint:,
      order_version: receipt_order_version || order_version, item_id:,
      actor_id: receipt_actor_id || authorization.fetch(:actor_id),
      occurred_at: receipt_occurred_at, result_metadata: receipt_metadata
    )
    append_runtime_order_event(
      runtime, references:, authorization:, event_id:, operation: "item_update",
      event_type: "orders.order.item_quantity_changed",
      registration_id: "c4000000-0000-4000-8000-000000000203",
      order_id:, idempotency_key:,
      before_state: metadata_before_state || before_state,
      after_state:, audit_actor:
    )

    if rollback_before_completion
      runtime.exec("ROLLBACK")
    else
      runtime.exec_params(
        "SELECT public.order_complete_commercial_transition($1::uuid, $2::uuid)",
        [ context_id, event_id ]
      )
      after_completion&.call
      runtime.exec("COMMIT")
    end
    { context_id:, event_id:, receipt_id: }
  end

  def expect_runtime_quantity_transition_rejected(runtime, sqlstate, **arguments)
    perform_runtime_quantity_transition(runtime, **arguments)
    raise "expected forged Order transition denial"
  rescue PG::Error => error
    expect(error.result.error_field(PG::Result::PG_DIAG_SQLSTATE)).to eq(sqlstate)
  ensure
    runtime.exec("ROLLBACK") if runtime.transaction_status != PG::PQTRANS_IDLE
  end

  def perform_runtime_reprice_transition(
    runtime, references:, authorization:, order_id:, item_id:, terms:, idempotency_key:
  )
    before_row = runtime.exec_params(
      "SELECT * FROM public.order_items WHERE id = $1::uuid", [ item_id ]
    ).first
    sequence = Integer(runtime.exec_params(<<~SQL, [ item_id ]).getvalue(0, 0)) + 1
      SELECT count(*) FROM public.order_repricing_acceptances WHERE order_item_id = $1::uuid
    SQL
    # Keep the fixture behind PostgreSQL's statement clock. The host and
    # disposable database clocks can differ by a few milliseconds.
    quote_at = Time.now.utc - 1.second
    request_fingerprint = Digest::SHA256.hexdigest("#{idempotency_key}/#{terms.fetch(:price_version_id)}")
    receipt_id = SecureRandom.uuid
    event_id = SecureRandom.uuid
    before_state = runtime_reprice_state(before_row, sequence:)
    after_state = {
      "item_id" => item_id,
      "price_version_id" => terms.fetch(:price_version_id),
      "publication_decision_reference" => terms.fetch(:publication_decision_reference),
      "evidence_fingerprint" => terms.fetch(:evidence_fingerprint),
      "unit_price_amount" => terms.fetch(:unit_price_amount),
      "currency_code" => "VND",
      "quantity" => Integer(before_row.fetch("quantity")),
      "sequence" => sequence
    }

    runtime.exec("BEGIN")
    context_id = open_runtime_order_transition(
      runtime, references:, authorization:, operation: "draft_reprice",
      branch_id: references.fetch(:branch_id), order_id:, item_id: nil,
      idempotency_key:, request_fingerprint:
    )
    runtime.exec_params(
      <<~SQL,
        UPDATE public.order_items
        SET price_version_id = $2::uuid,
            publication_decision_reference = $3::uuid,
            unit_price_amount = $4::bigint,
            line_total_amount = $4::bigint * quantity,
            quote_evaluated_at = $5::timestamptz,
            quote_accepted_at = $5::timestamptz,
            quote_evidence_fingerprint = $6,
            updated_at = now()
        WHERE id = $1::uuid
      SQL
      [
        item_id, terms.fetch(:price_version_id), terms.fetch(:publication_decision_reference),
        terms.fetch(:unit_price_amount), quote_at.iso8601(6), terms.fetch(:evidence_fingerprint)
      ]
    )
    order_version = runtime.exec_params(
      "UPDATE public.orders SET total_amount = $2, lock_version = lock_version + 1, " \
        "updated_at = now() WHERE id = $1::uuid RETURNING lock_version",
      [ order_id, terms.fetch(:unit_price_amount) * Integer(before_row.fetch("quantity")) ]
    ).first.fetch("lock_version")
    insert_runtime_order_receipt(
      runtime, id: receipt_id, branch_id: references.fetch(:branch_id), order_id:,
      operation: "draft_reprice", idempotency_key:, request_fingerprint:,
      order_version:, item_id: nil, actor_id: authorization.fetch(:actor_id),
      result_metadata: { "changed_item_ids" => [ item_id ] }
    )
    append_runtime_order_event(
      runtime, references:, authorization:, event_id:, operation: "draft_reprice",
      event_type: "orders.order.draft_repriced",
      registration_id: "c4000000-0000-4000-8000-000000000205",
      order_id:, idempotency_key:, before_state: [ before_state ], after_state: [ after_state ]
    )
    runtime.exec_params(
      "SELECT public.order_complete_commercial_transition($1::uuid, $2::uuid)",
      [ context_id, event_id ]
    )
    runtime.exec("COMMIT")
  ensure
    runtime.exec("ROLLBACK") if runtime.transaction_status != PG::PQTRANS_IDLE
  end

  def insert_runtime_order_receipt(
    runtime, id:, branch_id:, order_id:, operation:, idempotency_key:,
    request_fingerprint:, order_version:, item_id:, actor_id:,
    occurred_at: Time.now.utc, result_metadata: {}
  )
    runtime.exec_params(
      <<~SQL,
        INSERT INTO public.order_operation_receipts (
          id, branch_id, order_id, operation_type, idempotency_key,
          request_fingerprint, result_order_version, result_item_id, actor_id,
          occurred_at, result_metadata, created_at, updated_at
        ) VALUES (
          $1::uuid, $2::uuid, $3::uuid, $4::varchar, $5::varchar,
          $6::varchar, $7::integer, $8::uuid, $9::uuid,
          $10::timestamptz, $11::jsonb, now(), now()
        )
      SQL
      [
        id, branch_id, order_id, operation, idempotency_key, request_fingerprint,
        order_version, item_id, actor_id, occurred_at.iso8601(6), JSON.generate(result_metadata)
      ]
    )
  end

  def append_runtime_order_event(
    runtime, references:, authorization:, event_id:, operation:, event_type:,
    registration_id:, order_id:, idempotency_key:, before_state:, after_state:,
    audit_actor: nil, capability: "pos.orders.update",
    assurance_id: authorization.fetch(:order_assurance_id)
  )
    actor = audit_actor || authorization
    before_json = Orders::Application::OrderEvidence.canonical_json(before_state)
    after_json = Orders::Application::OrderEvidence.canonical_json(after_state)
    metadata = {
      "operation" => operation,
      "branch_reference" => references.fetch(:branch_id),
      "capability" => capability,
      "authority_kind" => "owner",
      "role_assignment_reference" => authorization.fetch(:role_assignment_id),
      "employee_reference" => "none",
      "assurance_reference" => assurance_id,
      "authorization_reference" => authorization.fetch(:correlation_id),
      "before_state" => before_json,
      "before_state_digest" => Digest::SHA256.hexdigest(before_json),
      "after_state" => after_json,
      "after_state_digest" => Digest::SHA256.hexdigest(after_json)
    }
    stable_key = "orders/#{operation}/#{order_id}/#{Digest::SHA256.hexdigest(idempotency_key)}"
    runtime.exec_params(
      <<~SQL,
        SELECT * FROM public.audit_evidence_append_organization_event(
          $1::uuid, $2::uuid, $3::uuid, 'security_critical'::varchar,
          'orders.pos_operations'::varchar, $4::varchar, $5::varchar, 1::smallint,
          $6::timestamptz, $7::uuid, $8::uuid, $9::uuid, NULL::uuid,
          'orders.order'::varchar, $10::uuid, 'succeeded'::varchar, $11::jsonb
        )
      SQL
      [
        event_id, references.fetch(:organization_id), registration_id, stable_key,
        event_type, Time.now.utc.iso8601(6), actor.fetch(:actor_id),
        actor.fetch(:session_id), authorization.fetch(:correlation_id), order_id,
        JSON.generate(metadata)
      ]
    )
  end

  def runtime_item_state(row)
    {
      "item_id" => row.fetch("id"),
      "variant_id" => row.fetch("variant_id"),
      "price_version_id" => row.fetch("price_version_id"),
      "publication_decision_reference" => row.fetch("publication_decision_reference"),
      "evidence_fingerprint" => row.fetch("quote_evidence_fingerprint"),
      "quantity" => Integer(row.fetch("quantity")),
      "unit_price_amount" => Integer(row.fetch("unit_price_amount")),
      "line_total_amount" => Integer(row.fetch("line_total_amount")),
      "currency_code" => row.fetch("currency_code")
    }
  end

  def runtime_reprice_state(row, sequence:)
    {
      "item_id" => row.fetch("id"),
      "price_version_id" => row.fetch("price_version_id"),
      "publication_decision_reference" => row.fetch("publication_decision_reference"),
      "evidence_fingerprint" => row.fetch("quote_evidence_fingerprint"),
      "unit_price_amount" => Integer(row.fetch("unit_price_amount")),
      "currency_code" => row.fetch("currency_code"),
      "quantity" => Integer(row.fetch("quantity")),
      "sequence" => sequence
    }
  end

  def exercise_concurrent_order_item_transfer_rejection(
    database, username, password, references:, authorization:, fixture:
  )
    configuration = database.rails_configuration(username:, password:)
    connections = 2.times.map do
      PG.connect(
        host: configuration.fetch(:host), port: configuration.fetch(:port),
        dbname: configuration.fetch(:database), user: username, password:
      )
    end
    deleting, reinserting = connections
    deleting.exec("BEGIN")
    open_runtime_order_transition(
      deleting, references:, authorization:, operation: "item_remove",
      branch_id: references.fetch(:branch_id), order_id: fixture.fetch(:concurrent_order_id),
      item_id: fixture.fetch(:concurrent_item_id),
      idempotency_key: "runtime-concurrent-item-remove", request_fingerprint: "c" * 64
    )
    deleting.exec_params(
      "DELETE FROM public.order_items WHERE id = $1::uuid", [ fixture.fetch(:concurrent_item_id) ]
    )
    expect_transaction_sqlstate(reinserting, "42501") do
      open_runtime_order_transition(
        reinserting, references:, authorization:, operation: "item_add",
        branch_id: references.fetch(:branch_id),
        order_id: fixture.fetch(:concurrent_target_order_id),
        item_id: fixture.fetch(:concurrent_item_id),
        idempotency_key: "runtime-concurrent-item-reinsert", request_fingerprint: "d" * 64
      )
    end
    deleting.exec("ROLLBACK")
    expect(database.query_value(<<~SQL)).to eq(fixture.fetch(:concurrent_order_id))
      SELECT order_id::text FROM public.order_items
      WHERE id = '#{fixture.fetch(:concurrent_item_id)}'::uuid
    SQL
    expect(database.query_value(<<~SQL)).to eq("0")
      SELECT count(*) FROM public.order_item_ownerships
      WHERE order_item_id = '#{fixture.fetch(:concurrent_item_id)}'::uuid
        AND retired_at IS NOT NULL
    SQL
  ensure
    connections&.each do |connection|
      connection.exec("ROLLBACK") if connection.transaction_status != PG::PQTRANS_IDLE
      connection.close
    end
  end

  def exercise_concurrent_order_transition_acceptance(
    database, username, password, references:, authorization:, fixture:
  )
    configuration = database.rails_configuration(username:, password:)
    connections = 2.times.map do
      PG.connect(
        host: configuration.fetch(:host), port: configuration.fetch(:port),
        dbname: configuration.fetch(:database), user: username, password:
      )
    end
    first, second = connections
    first_holds_item = Queue.new
    release_first = Queue.new
    outcomes = Queue.new
    first_worker = Thread.new do
      perform_runtime_quantity_transition(
        first, references:, authorization:,
        order_id: fixture.fetch(:concurrent_order_id),
        item_id: fixture.fetch(:concurrent_item_id), quantity: 2,
        idempotency_key: "runtime-concurrent-acceptance-first",
        after_item_update: -> { first_holds_item << true; release_first.pop }
      )
      outcomes << :first_committed
    rescue StandardError => error
      outcomes << error
    end
    raise "First Order transition did not reach its row lock" unless first_holds_item.pop(timeout: 5)
    second_worker = Thread.new do
      perform_runtime_quantity_transition(
        second, references:, authorization:,
        order_id: fixture.fetch(:concurrent_order_id),
        item_id: fixture.fetch(:concurrent_item_id), quantity: 3,
        idempotency_key: "runtime-concurrent-acceptance-second"
      )
      outcomes << :second_committed
    rescue StandardError => error
      outcomes << error
    end
    wait_for_backend_lock(database, pid: second.backend_pid)
    release_first << true
    [ first_worker, second_worker ].each { |worker| worker.join(5) }
    expect(first_worker).not_to be_alive
    expect(second_worker).not_to be_alive

    results = 2.times.map { outcomes.pop }
    expect(results).to include(:first_committed)
    rejected = results.find { |result| result.is_a?(PG::Error) }
    expect(rejected).to be_a(PG::Error)
    expect(rejected.result.error_field(PG::Result::PG_DIAG_SQLSTATE)).to eq("42501")
    expect(database.query_value(<<~SQL)).to eq("2")
      SELECT quantity FROM public.order_items
      WHERE id = '#{fixture.fetch(:concurrent_item_id)}'::uuid
    SQL
    expect(database.query_value(<<~SQL)).to eq("1")
      SELECT count(*) FROM public.order_repricing_acceptances
      WHERE order_item_id = '#{fixture.fetch(:concurrent_item_id)}'::uuid
    SQL
  ensure
    release_first&.push(true) if first_worker&.alive?
    [ first_worker, second_worker ].compact.each { |worker| worker.join(5) }
    connections&.each do |connection|
      connection.exec("ROLLBACK") if connection.transaction_status != PG::PQTRANS_IDLE
      connection.close
    end
  end

  def wait_for_backend_lock(database, pid:)
    deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + 5
    loop do
      waiting = database.query_value(<<~SQL)
        SELECT count(*)
        FROM pg_stat_activity
        WHERE datname = current_database()
          AND pid = #{Integer(pid)}
          AND state = 'active'
          AND wait_event_type = 'Lock'
      SQL
      return if waiting.to_i.positive?
      raise "Order transition worker did not reach a PostgreSQL lock wait" if
        Process.clock_gettime(Process::CLOCK_MONOTONIC) >= deadline

      sleep 0.01
    end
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
