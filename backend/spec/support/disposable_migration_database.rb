require "open3"
require "openssl"
require "pg"
require "securerandom"
require "tmpdir"

class DisposableMigrationDatabase
  COMMAND_TIMEOUT_SECONDS = 60
  DATABASE_PREFIX = "after_four_migration_evidence_test_"
  ALL_MIGRATION_VERSIONS = Dir[
    File.expand_path("../../db/migrate/*.rb", __dir__)
  ].map { |path| File.basename(path).split("_", 2).first }.sort.freeze

  CommandResult = Data.define(:command, :stdout, :stderr, :status) do
    def success?
      status.success?
    end
  end

  def self.open
    database = new
    database.create!
    yield database
  ensure
    database&.drop!
  end

  attr_reader :name

  def initialize
    @owned_roles = []
    @gate_c2_pool_managed = gate_c2_pool_path?
    @name = if @gate_c2_pool_managed
      lease_gate_c2_database!
    else
      "#{DATABASE_PREFIX}#{Process.pid}_#{SecureRandom.hex(6)}"
    end
  end

  def create!
    return true if @gate_c2_pool_managed

    with_admin_connection do |connection|
      connection.exec("CREATE DATABASE #{quoted_name}")
    end
  end

  def drop!
    if @gate_c2_pool_managed
      return true if @gate_c2_released

      @gate_c2_pool.release!(purpose: @gate_c2_lease_purpose)
      @gate_c2_released = true
      return true
    end

    validate_name!
    with_admin_connection do |connection|
      connection.exec("DROP DATABASE IF EXISTS #{quoted_name} WITH (FORCE)")
      @owned_roles.reverse_each do |role|
        connection.exec("DROP ROLE IF EXISTS #{PG::Connection.quote_ident(role)}")
      end
    end
  end

  def track_owned_roles!(*roles)
    raise "Gate C2 pooled proof cannot own roles" if @gate_c2_pool_managed
    raise "Unsafe role identifier" unless roles.all? { |role| role.match?(/\A[a-z0-9_]+\z/) }

    @owned_roles.concat(roles)
  end

  def load_structure!
    result = run_rails(
      "bin/rails", "db:schema:load",
      schema_path: Rails.root.join("db/structure.sql").to_s
    )
    raise_command_failure(result) unless result.success?
    result
  end

  def migrate!(target: nil, allow_failure: false)
    target_expression = target ? target.to_i.to_s : "nil"
    result = run_rails(
      "bin/rails", "runner",
      "ActiveRecord::Migration.verbose = false; " \
        "ActiveRecord::Base.connection_pool.migration_context.migrate(#{target_expression})"
    )
    return result if allow_failure

    raise_command_failure(result) unless result.success?
    result
  end

  def migrate_up!(version:, allow_failure: false)
    result = run_rails(
      "bin/rails", "runner",
      "ActiveRecord::Migration.verbose = false; " \
        "ActiveRecord::Base.connection_pool.migration_context.up(#{version.to_i})"
    )
    return result if allow_failure

    raise_command_failure(result) unless result.success?
    result
  end

  def migrate_down!(version:, allow_failure: false)
    result = run_rails(
      "bin/rails", "runner",
      "ActiveRecord::Migration.verbose = false; " \
        "ActiveRecord::Base.connection_pool.migration_context.down(#{version.to_i})"
    )
    return result if allow_failure

    raise_command_failure(result) unless result.success?
    result
  end

  def migration_versions
    with_connection do |connection|
      connection.exec("SELECT version FROM schema_migrations ORDER BY version").column_values(0)
    end
  end

  def server_version
    query_value("SHOW server_version")
  end

  def execute(sql, params = [])
    with_connection do |connection|
      params.empty? ? connection.exec(sql) : connection.exec_params(sql, params)
    end
  end

  def execute_as(role, sql)
    raise "Unsafe role identifier" unless role.match?(/\A[a-z0-9_]+\z/)

    with_connection do |connection|
      connection.exec("SET SESSION AUTHORIZATION #{PG::Connection.quote_ident(role)}")
      connection.exec(sql)
    end
  end

  def with_sql_connection
    with_connection { |connection| yield connection }
  end

  def with_active_record_connection
    original_configuration = ActiveRecord::Base.connection_db_config.configuration_hash
    ActiveRecord::Base.establish_connection(original_configuration.merge(database: name))
    yield
  ensure
    ActiveRecord::Base.establish_connection(original_configuration) if original_configuration
  end

  def query_value(sql)
    with_connection { |connection| connection.exec(sql).getvalue(0, 0) }
  end

  private

  def gate_c2_pool_path?
    ENV.key?("AFTER_FOUR_GATE_C2_DATABASE_POOL_PATH")
  end

  def lease_gate_c2_database!
    require Rails.root.join("../tools/gate_c2/lib/after_four/gate_c2")

    required = %w[
      AFTER_FOUR_GATE_C2_DATABASE_POOL_PATH
      AFTER_FOUR_GATE_C2_CANDIDATE_SHA256
      AFTER_FOUR_GATE_C2_MANIFEST_SHA256
      AFTER_FOUR_GATE_C2_EXECUTION_ID
    ]
    missing = required.reject { |name| ENV.fetch(name, "").match?(/\S/) }
    raise "Incomplete Gate C2 database-pool binding: #{missing.join(', ')}" unless missing.empty?

    @gate_c2_pool = AfterFour::GateC2::DatabaseInventory::FilePool.new(
      path: ENV.fetch("AFTER_FOUR_GATE_C2_DATABASE_POOL_PATH"),
      candidate_sha256: ENV.fetch("AFTER_FOUR_GATE_C2_CANDIDATE_SHA256"),
      manifest_sha256: ENV.fetch("AFTER_FOUR_GATE_C2_MANIFEST_SHA256"),
      execution_id: ENV.fetch("AFTER_FOUR_GATE_C2_EXECUTION_ID")
    )
    @gate_c2_lease_purpose = "disposable-#{Process.pid}-#{SecureRandom.hex(6)}"
    @gate_c2_pool.lease!(purpose: @gate_c2_lease_purpose)
  end

  def run_rails(*command, schema_path: nil)
    temporary_schema_path = schema_path.nil?
    schema_dump_path = schema_path || File.join(Dir.tmpdir, "#{name}_structure.sql")
    environment = {
      "RAILS_ENV" => "test",
      "POSTGRES_TEST_DATABASE" => name,
      "AFTER_FOUR_TEST_DATABASE_MODE" =>
        ENV.fetch("AFTER_FOUR_TEST_DATABASE_MODE") == "ci" ? "ci_child" : "runner_child",
      "SCHEMA" => schema_dump_path
    }
    if environment.fetch("AFTER_FOUR_TEST_DATABASE_MODE") == "runner_child"
      environment["AFTER_FOUR_TEST_DELEGATION_SHA256"] = OpenSSL::HMAC.hexdigest(
        "SHA256", ENV.fetch("AFTER_FOUR_TEST_AUTHORIZATION_TOKEN"), name
      )
    end

    stdout = +""
    stderr = +""
    status = nil
    Open3.popen3(environment, *command, chdir: Rails.root.to_s, pgroup: true) do |stdin, child_stdout, child_stderr, wait_thread|
      stdin.close
      stdout_reader = Thread.new { child_stdout.read }
      stderr_reader = Thread.new { child_stderr.read }

      unless wait_thread.join(COMMAND_TIMEOUT_SECONDS)
        terminate_process_group(wait_thread.pid)
        wait_thread.join(5)
        raise "Timed out after #{COMMAND_TIMEOUT_SECONDS}s: #{command.join(' ')}"
      end

      status = wait_thread.value
      stdout = stdout_reader.value
      stderr = stderr_reader.value
    ensure
      stdout_reader&.kill if stdout_reader&.alive?
      stderr_reader&.kill if stderr_reader&.alive?
    end

    CommandResult.new(command: command.freeze, stdout:, stderr:, status:)
  ensure
    File.delete(schema_dump_path) if temporary_schema_path && schema_dump_path && File.exist?(schema_dump_path)
  end

  def terminate_process_group(pid)
    Process.kill("TERM", -pid)
    sleep 0.1
    Process.kill("KILL", -pid)
  rescue Errno::ESRCH
    nil
  end

  def raise_command_failure(result)
    raise <<~MESSAGE
      Command failed (#{result.status.exitstatus}): #{result.command.join(' ')}
      stdout:
      #{result.stdout}
      stderr:
      #{result.stderr}
    MESSAGE
  end

  def with_connection
    connection = PG.connect(**connection_options.merge(dbname: name, connect_timeout: 5))
    connection.exec("SET statement_timeout = '10s'")
    yield connection
  ensure
    connection&.close
  end

  def with_admin_connection
    connection = PG.connect(**connection_options.merge(dbname: "postgres", connect_timeout: 5))
    connection.exec("SET statement_timeout = '10s'")
    yield connection
  ensure
    connection&.close
  end

  def connection_options
    configuration = ActiveRecord::Base.connection_db_config.configuration_hash
    {
      host: configuration.fetch(:host),
      port: configuration.fetch(:port),
      user: configuration.fetch(:username),
      password: configuration.fetch(:password)
    }
  end

  def quoted_name
    validate_name!
    PG::Connection.quote_ident(name)
  end

  def validate_name!
    return if name.match?(/\A#{DATABASE_PREFIX}[a-zA-Z0-9_]+\z/)

    raise "Refusing disposable database operation for unsafe name: #{name.inspect}"
  end
end
