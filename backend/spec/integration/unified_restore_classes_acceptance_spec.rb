require "rails_helper"
require "digest"
require "json"
require "open3"
require "tmpdir"
require_relative "../support/disposable_migration_database"

RSpec.describe "Unified restore class orchestration" do
  self.use_transactional_tests = false

  it "loads structure.sql and binds the actual psql invocation to accepted ledger evidence" do
    DisposableMigrationDatabase.open do |control_database|
      DisposableMigrationDatabase.open do |target|
        control, authenticator = installed_control_plane(control_database)
        source_path = Rails.root.join("db/structure.sql")
        request = request_attributes("structure_sql")
        tool = process_tool(
          command: [ "psql", "--dbname", target.name, "--set", "ON_ERROR_STOP=1", "--file", "db/structure.sql" ],
          source_path:, source_kind: "structure_sql", source_identity: "repository.structure_sql",
          storage_identity: "database.#{target.name}",
          preflight: -> { target.query_value("SELECT count(*) FROM pg_tables WHERE schemaname = 'public'") },
          postflight: -> { target.query_value("SELECT to_regclass('public.organization_audit_events')::text") }
        )

        result = orchestrator(control, authenticator, "structure_sql", tool).execute(**request)

        expect(result.status).to eq(:accepted)
        expect(target.server_version).to start_with("18.7")
        expect(target.query_value("SHOW server_encoding")).to eq("UTF8")
        expect_bound_manifest(control, request)
      end
    end
  end

  it "records an actual failed psql restore command and keeps the target quarantined" do
    DisposableMigrationDatabase.open do |control_database|
      DisposableMigrationDatabase.open do |target|
        control, authenticator = installed_control_plane(control_database)
        source_path = Rails.root.join("db/structure.sql")
        request = request_attributes("structure_sql")
        tool = process_tool(
          command: [ "psql", "--dbname", target.name, "--set", "ON_ERROR_STOP=1", "--command", "CREATE TABLE broken(" ],
          source_path:, source_kind: "structure_sql", source_identity: "repository.structure_sql",
          storage_identity: "database.#{target.name}",
          preflight: -> { target.query_value("SELECT current_database()") },
          postflight: -> { raise "postflight must not run after failed restore" }
        )

        result = orchestrator(control, authenticator, "structure_sql", tool).execute(**request)

        expect(result.status).to eq(:rejected)
        expect(target.query_value("SELECT to_regclass('public.broken') IS NULL")).to eq("t")
        manifest = control.evidence_manifest(attempt_id: request.fetch(:attempt_id))
        expect(manifest.map { |row| row.fetch("evidence_type") }).to contain_exactly(
          "target_preflight", "restore_execution"
        )
        execution = manifest.find { |row| row.fetch("evidence_type") == "restore_execution" }
        expect(execution.fetch("validation_outcome")).to eq("failed")
        expect(control.accepted_generation(
          target_identity: request.fetch(:target_identity), target_generation: request.fetch(:target_generation)
        )).to be_nil
      end
    end
  end

  it "restores a custom archive into an existing database through the orchestrator" do
    Dir.mktmpdir("af-unified-logical-existing-") do |directory|
      archive = File.join(directory, "source.dump")
      expected_id = SecureRandom.uuid
      DisposableMigrationDatabase.open do |source|
        source.load_structure!
        insert_synthetic_organization(source, expected_id)
        run_command!("pg_dump", "--format=custom", "--file", archive, source.name)
      end

      DisposableMigrationDatabase.open do |control_database|
        DisposableMigrationDatabase.open do |target|
          control, authenticator = installed_control_plane(control_database)
          request = request_attributes("logical_existing")
          tool = process_tool(
            command: [ "pg_restore", "--exit-on-error", "--dbname", target.name, archive ],
            source_path: archive, source_kind: "logical_archive", source_identity: "acceptance.logical_existing",
            storage_identity: "database.#{target.name}",
            preflight: -> { target.query_value("SELECT to_regclass('public.organizations') IS NULL") },
            postflight: -> { target.query_value("SELECT id::text FROM organizations WHERE id = '#{expected_id}'") }
          )

          result = orchestrator(control, authenticator, "logical_existing", tool).execute(**request)

          expect(result.status).to eq(:accepted)
          expect(target.query_value("SELECT id::text FROM organizations WHERE id = '#{expected_id}'")).to eq(expected_id)
          expect_bound_manifest(control, request)
        end
      end
    end
  end

  it "lets the archive create its database and binds that actual invocation to the ledger" do
    Dir.mktmpdir("af-unified-logical-create-") do |directory|
      archive = File.join(directory, "source.dump")
      source = DisposableMigrationDatabase.new
      source.create!
      expected_id = SecureRandom.uuid
      begin
        source.load_structure!
        insert_synthetic_organization(source, expected_id)
        run_command!("pg_dump", "--format=custom", "--create", "--file", archive, source.name)
        source.drop!

        DisposableMigrationDatabase.open do |control_database|
          control, authenticator = installed_control_plane(control_database)
          request = request_attributes("logical_create")
          tool = process_tool(
            command: [ "pg_restore", "--exit-on-error", "--create", "--dbname", "postgres", archive ],
            source_path: archive, source_kind: "logical_archive", source_identity: "acceptance.logical_create",
            storage_identity: "database.#{source.name}",
            preflight: -> { database_exists?(source.name).to_s },
            postflight: -> { source.query_value("SELECT id::text FROM organizations WHERE id = '#{expected_id}'") }
          )

          result = orchestrator(control, authenticator, "logical_create", tool).execute(**request)

          expect(result.status).to eq(:accepted)
          expect(source.query_value("SELECT current_database()")).to eq(source.name)
          expect_bound_manifest(control, request)
        end
      ensure
        source.drop!
      end
    end
  end

  def installed_control_plane(database)
    configuration = database_configuration
    factory = lambda do
      PG.connect(
        host: configuration.fetch(:host), port: configuration.fetch(:port),
        user: configuration.fetch(:username), password: configuration.fetch(:password), dbname: database.name
      )
    end
    ledger = Platform::RestoreControl::Infrastructure::PostgresqlLedger.new(connection_factory: factory)
    ledger.install!
    authenticator = Platform::RestoreControl::Infrastructure::HmacProducerAuthenticator.new(
      "security_trust.restore_orchestrator" => "acceptance-only-secret"
    )
    clock = ticking_clock
    control = Platform::RestoreControl::Application::ControlPlane.new(ledger:, authenticator:, clock:)
    [ control, authenticator ]
  end

  def process_tool(command:, preflight:, postflight:, source_path:, source_kind:, source_identity:, storage_identity:)
    Platform::RestoreControl::Infrastructure::LocalProcessRestoreTool.new(
      command_builder: ->(_) { command },
      source_artifact: lambda do |_context|
        Platform::RestoreControl::Infrastructure::FileSourceArtifactDescriptor.call(
          path: source_path,
          kind: source_kind,
          identity: source_identity
        )
      end,
      target_attestation: lambda do |context|
        Platform::RestoreControl::Domain::TargetGenerationAttestation.new(
          target_identity: context.fetch(:target_identity),
          target_generation: context.fetch(:target_generation),
          environment_identity: "local.acceptance",
          database_system_identity: "postgres.cluster.acceptance",
          storage_identity:,
          postgresql_version: "18.7",
          observer_identity: "postgresql.acceptance"
        )
      end,
      environment_builder: ->(_) { command_environment },
      preflight: ->(_) { evidence("preflight", preflight.call) },
      postflight: lambda do |_context, invocation|
        value = postflight.call
        {
          "target_postflight" => evidence("postflight", value),
          "inventory_reconciliation" => evidence(
            "inventory", { "observed" => value, "execution_digest" => Digest::SHA256.hexdigest(invocation.evidence.fetch("restore_execution").content) }
          )
        }
      end,
      tool_name: File.basename(command.first),
      tool_version: "PostgreSQL 18.7"
    )
  end

  def evidence(stage, observed)
    {
      content: JSON.generate("stage" => stage, "observed" => observed),
      tool_metadata: { "collector" => "postgresql_acceptance", "stage" => stage }
    }
  end

  def orchestrator(control, authenticator, restore_class, tool)
    Platform::RestoreControl::Application::UnifiedOrchestrator.new(
      control_plane: control,
      authenticator:,
      restore_tools: { restore_class => tool },
      clock: ticking_clock
    )
  end

  def request_attributes(restore_class)
    {
      attempt_id: SecureRandom.uuid,
      invocation_id: SecureRandom.uuid,
      target_identity: "local.#{restore_class}.#{SecureRandom.hex(4)}",
      target_generation: SecureRandom.uuid,
      restore_class:,
      producer_identity: "security_trust.restore_orchestrator",
      evidence_manifest_id: SecureRandom.uuid
    }
  end

  def expect_bound_manifest(control, request)
    manifest = control.evidence_manifest(attempt_id: request.fetch(:attempt_id))
    expect(manifest.map { |row| row.fetch("evidence_type") }).to contain_exactly(
      "target_preflight", "restore_execution", "target_postflight", "inventory_reconciliation"
    )
    expect(manifest).to all include(
      "invocation_id" => request.fetch(:invocation_id),
      "target_generation" => request.fetch(:target_generation),
      "producer_identity" => request.fetch(:producer_identity),
      "verification_result" => "verified",
      "validation_outcome" => "passed"
    )
    execution = manifest.find { |row| row.fetch("evidence_type") == "restore_execution" }
    metadata = JSON.parse(execution.fetch("tool_metadata"))
    expect(metadata).to include("process_identity" => start_with("local-pid:"), "exit_status" => "0")
    expect(execution.fetch("content_digest")).to match(/\A[0-9a-f]{64}\z/)
  end

  def insert_synthetic_organization(database, id)
    brand_id = SecureRandom.uuid
    database.with_sql_connection do |connection|
      connection.exec("BEGIN")
      connection.exec_params(
        "INSERT INTO brands (id, organization_id, name, slug, platform_status, " \
        "platform_metadata, lock_version, created_at, updated_at) VALUES " \
        "($1, $2, 'Synthetic Unified Restore Brand', $3, 'active', '{}', 0, " \
        "CURRENT_TIMESTAMP, CURRENT_TIMESTAMP)",
        [ brand_id, id, "synthetic-restore-#{brand_id.delete('-')}" ]
      )
      connection.exec_params(
        "INSERT INTO organizations (id, brand_id, name, platform_status, platform_metadata, " \
        "lock_version, created_at, updated_at) VALUES " \
        "($1, $2, 'Synthetic Unified Restore Evidence', 'active', '{}', 0, " \
        "CURRENT_TIMESTAMP, CURRENT_TIMESTAMP)",
        [ id, brand_id ]
      )
      connection.exec("COMMIT")
    rescue StandardError
      connection.exec("ROLLBACK")
      raise
    end
  end

  def run_command!(*command)
    _stdout, stderr, status = Open3.capture3(command_environment, *command)
    raise "command failed: #{stderr}" unless status.success?
  end

  def database_exists?(name)
    connection = PG.connect(**pg_options("postgres"))
    connection.exec_params("SELECT 1 FROM pg_database WHERE datname = $1", [ name ]).ntuples == 1
  ensure
    connection&.close
  end

  def command_environment
    configuration = database_configuration
    {
      "PGHOST" => configuration.fetch(:host).to_s,
      "PGPORT" => configuration.fetch(:port).to_s,
      "PGUSER" => configuration.fetch(:username).to_s,
      "PGPASSWORD" => configuration.fetch(:password).to_s
    }
  end

  def pg_options(database)
    configuration = database_configuration
    {
      host: configuration.fetch(:host), port: configuration.fetch(:port),
      user: configuration.fetch(:username), password: configuration.fetch(:password), dbname: database
    }
  end

  def database_configuration
    ActiveRecord::Base.connection_db_config.configuration_hash
  end

  def ticking_clock
    now = Time.utc(2026, 11, 28)
    -> { now += 1 }
  end
end
