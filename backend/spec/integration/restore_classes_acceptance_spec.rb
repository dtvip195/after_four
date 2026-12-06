require "rails_helper"
require "open3"
require "tmpdir"
require_relative "../support/disposable_migration_database"

RSpec.describe "Disposable restore classes" do
  self.use_transactional_tests = false

  it "loads structure.sql into a newly created target and rejects malformed input" do
    DisposableMigrationDatabase.open do |target|
      result = target.load_structure!
      expect(result).to be_success
      expect(target.server_version).to start_with("18.7")
      expect(target.query_value("SHOW server_encoding")).to eq("UTF8")
      expect(target.query_value("SELECT to_regclass('public.organization_audit_events') IS NOT NULL")).to eq("t")
    end

    DisposableMigrationDatabase.open do |failed_target|
      malformed = run_command(
        "psql", "--dbname", failed_target.name, "--set", "ON_ERROR_STOP=1", "--command", "CREATE TABLE broken("
      )
      expect(malformed).not_to be_success
      expect(failed_target.query_value("SELECT to_regclass('public.broken') IS NULL")).to eq("t")
    end
  end

  it "restores a custom archive into a separately created target and rejects an altered archive" do
    Dir.mktmpdir("af-restore-existing-") do |directory|
      archive = File.join(directory, "source.dump")
      altered = File.join(directory, "altered.dump")
      source_name = nil
      expected_id = SecureRandom.uuid

      DisposableMigrationDatabase.open do |source|
        source_name = source.name
        source.load_structure!
        insert_synthetic_organization(source, expected_id)
        expect(run_command("pg_dump", "--format=custom", "--file", archive, source.name)).to be_success
      end

      DisposableMigrationDatabase.open do |target|
        expect(run_command("pg_restore", "--exit-on-error", "--dbname", target.name, archive)).to be_success
        expect(target.query_value("SELECT id::text FROM organizations WHERE id = '#{expected_id}'")).to eq(expected_id)
      end

      File.binwrite(altered, File.binread(archive).byteslice(0, 128))
      DisposableMigrationDatabase.open do |failed_target|
        result = run_command("pg_restore", "--exit-on-error", "--dbname", failed_target.name, altered)
        expect(result).not_to be_success
        expect(failed_target.query_value("SELECT to_regclass('public.organizations') IS NULL")).to eq("t")
      end
      expect(source_name).to start_with(DisposableMigrationDatabase::DATABASE_PREFIX)
    end
  end

  it "lets pg_restore create the isolated target and distinguishes it from the maintenance database" do
    Dir.mktmpdir("af-restore-create-") do |directory|
      archive = File.join(directory, "source-create.dump")
      altered = File.join(directory, "source-create-altered.dump")
      source = DisposableMigrationDatabase.new
      source.create!
      expected_id = SecureRandom.uuid
      begin
        source.load_structure!
        insert_synthetic_organization(source, expected_id)
        expect(run_command("pg_dump", "--format=custom", "--create", "--file", archive, source.name)).to be_success
        File.binwrite(altered, File.binread(archive).byteslice(0, 128))
        source.drop!

        failed = run_command("pg_restore", "--exit-on-error", "--create", "--dbname", "postgres", altered)
        expect(failed).not_to be_success
        expect(database_exists?(source.name)).to be(false)

        expect(run_command("pg_restore", "--exit-on-error", "--create", "--dbname", "postgres", archive)).to be_success
        expect(source.query_value("SELECT current_database() = '#{source.name}'")).to eq("t")
        expect(source.query_value("SELECT id::text FROM organizations WHERE id = '#{expected_id}'")).to eq(expected_id)
      ensure
        source.drop!
      end
    end
  end

  def insert_synthetic_organization(database, id)
    brand_id = SecureRandom.uuid
    database.with_sql_connection do |connection|
      connection.exec("BEGIN")
      connection.exec_params(
        "INSERT INTO brands (id, organization_id, name, slug, platform_status, " \
        "platform_metadata, lock_version, created_at, updated_at) VALUES " \
        "($1, $2, 'Synthetic Restore Brand', $3, 'active', '{}', 0, " \
        "CURRENT_TIMESTAMP, CURRENT_TIMESTAMP)",
        [ brand_id, id, "synthetic-restore-#{brand_id.delete('-')}" ]
      )
      connection.exec_params(
        "INSERT INTO organizations (id, brand_id, name, platform_status, platform_metadata, " \
        "lock_version, created_at, updated_at) VALUES " \
        "($1, $2, 'Synthetic Restore Evidence', 'active', '{}', 0, " \
        "CURRENT_TIMESTAMP, CURRENT_TIMESTAMP)",
        [ id, brand_id ]
      )
      connection.exec("COMMIT")
    rescue StandardError
      connection.exec("ROLLBACK")
      raise
    end
  end

  def run_command(*command)
    configuration = ActiveRecord::Base.connection_db_config.configuration_hash
    environment = {
      "PGHOST" => configuration.fetch(:host).to_s,
      "PGPORT" => configuration.fetch(:port).to_s,
      "PGUSER" => configuration.fetch(:username).to_s,
      "PGPASSWORD" => configuration.fetch(:password).to_s
    }
    _stdout, _stderr, status = Open3.capture3(environment, *command)
    status
  end

  def database_exists?(name)
    configuration = ActiveRecord::Base.connection_db_config.configuration_hash
    connection = PG.connect(
      host: configuration.fetch(:host), port: configuration.fetch(:port),
      user: configuration.fetch(:username), password: configuration.fetch(:password), dbname: "postgres"
    )
    connection.exec_params("SELECT 1 FROM pg_database WHERE datname = $1", [ name ]).ntuples == 1
  ensure
    connection&.close
  end
end
