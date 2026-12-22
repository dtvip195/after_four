require "digest"
require "fileutils"
require "json"
require "open3"
require "pg"
require "securerandom"
require "socket"
require "tmpdir"
require_relative "test_database_safety"

module AfterFour
  module DisposableTestEnvironment
    class Error < StandardError; end
    class OwnershipMismatch < Error; end

    Evidence = Data.define(:container_id, :invocation_id, :cluster_id, :database, :database_oid,
      :database_owner, :database_marker, :host, :port) do
      def verify!(observed)
        members.each do |field|
          next if public_send(field).to_s == observed.public_send(field).to_s
          raise OwnershipMismatch, "cleanup ownership mismatch: #{field}"
        end
        true
      end
    end

    class Commands
      def capture!(*command)
        stdout, stderr, status = Open3.capture3(*command)
        raise Error, stderr.strip.empty? ? "command failed" : stderr.strip unless status.success?
        stdout.strip
      end

      def run!(*command)
        raise Error, "command failed" unless system(*command)
      end
    end

    class ChildSupervisor
      attr_reader :received_signal

      def install
        @previous = %w[INT TERM].to_h { |signal| [ signal, Signal.trap(signal) { interrupt(signal) } ] }
      end

      def restore
        @previous&.each { |signal, handler| Signal.trap(signal, handler) }
      end

      def run(environment, command, chdir:)
        @child_pid = Process.spawn(environment, *command, chdir:, pgroup: true)
        started = nil
        interrupt(received_signal) if received_signal
        loop do
          waited = Process.waitpid2(@child_pid, Process::WNOHANG)
          if waited
            @child_pid = nil
            return waited.last
          end
          if received_signal
            started ||= Process.clock_gettime(Process::CLOCK_MONOTONIC)
            Process.kill("KILL", -@child_pid) if Process.clock_gettime(Process::CLOCK_MONOTONIC) - started >= 10
          end
          sleep 0.05
        end
      end

      private

      def interrupt(signal)
        @received_signal ||= signal
        Process.kill("TERM", -@child_pid) if @child_pid
      rescue Errno::ESRCH
        nil
      end
    end

    class DockerPostgres
      IMAGE = "postgres:18.7"
      LABEL = "com.afterfour.test.invocation"
      attr_reader :directory, :manifest_path, :evidence

      def self.create!(commands: Commands.new)
        new(commands:).tap(&:create!)
      end

      def initialize(commands:)
        @commands = commands
        @invocation_id = SecureRandom.hex(12)
        @database = "after_four_test_run_#{@invocation_id}"
        @username = "after_four_runner_#{@invocation_id[0, 12]}"
        @password = SecureRandom.base64(36)
        @authorization_token = SecureRandom.base64(36)
        @database_marker = Digest::SHA256.hexdigest("#{@invocation_id}:#{SecureRandom.hex(32)}")
        @directory = Dir.mktmpdir("after-four-test-#{@invocation_id}-")
        File.chmod(0o700, @directory)
        @manifest_path = File.join(@directory, "recovery.json")
      end

      def create!
        @commands.capture!("docker", "version", "--format", "{{.Server.Version}}")
        password_path = private_file("postgres-password", @password)
        @container_id = @commands.capture!("docker", "create", "--name", "after-four-test-#{@invocation_id}",
          "--label", "#{LABEL}=#{@invocation_id}", "--publish", "127.0.0.1::5432",
          "--tmpfs", "/var/lib/postgresql:rw,noexec,nosuid,size=1073741824",
          "--mount", "type=bind,src=#{File.realpath(password_path)},dst=/run/secrets/postgres_password,readonly",
          "--env", "PGDATA=/var/lib/postgresql/data", "--env", "POSTGRES_USER=#{@username}",
          "--env", "POSTGRES_PASSWORD_FILE=/run/secrets/postgres_password", "--env", "POSTGRES_DB=postgres", IMAGE)
        write_manifest("state" => "container_created")
        @commands.run!("docker", "start", @container_id)
        @port = container_port
        connection = wait_for_postgres
        cluster_id = connection.exec("SELECT system_identifier::text FROM pg_control_system()").getvalue(0, 0)
        connection.exec("CREATE DATABASE #{PG::Connection.quote_ident(@database)} OWNER #{PG::Connection.quote_ident(@username)}")
        connection.exec("COMMENT ON DATABASE #{PG::Connection.quote_ident(@database)} IS #{connection.escape_literal(@database_marker)}")
        row = database_identity(connection)
        @evidence = Evidence.new(container_id: @container_id, invocation_id: @invocation_id, cluster_id:,
          database: @database, database_oid: row.fetch("oid"), database_owner: row.fetch("owner"),
          database_marker: row.fetch("marker"), host: "127.0.0.1", port: @port)
        connection.close
        write_authorization
        write_manifest("state" => "ready")
        verify_ownership!
        self
      rescue StandardError
        safe_remove_uninitialized_container unless evidence
        raise
      end

      def child_environment
        ENV.to_h.reject { |name, _| database_selector?(name) }.merge(
          "RAILS_ENV" => "test", "AFTER_FOUR_TEST_DATABASE_MODE" => "runner",
          "AFTER_FOUR_TEST_INVOCATION_ID" => @invocation_id,
          "AFTER_FOUR_TEST_AUTHORIZATION_FILE" => authorization_path,
          "AFTER_FOUR_TEST_AUTHORIZATION_TOKEN" => @authorization_token,
          "POSTGRES_HOST" => "127.0.0.1", "POSTGRES_PORT" => @port.to_s,
          "POSTGRES_USER" => @username, "POSTGRES_PASSWORD" => @password,
          "POSTGRES_TEST_DATABASE" => @database, "SCHEMA" => File.join(@directory, "structure.sql"))
      end

      def preparation_environment
        source_schema = File.expand_path("../../db/structure.sql", __dir__)
        isolated_schema = File.join(@directory, "preparation-structure.sql")
        FileUtils.cp(source_schema, isolated_schema)
        child_environment.merge("SCHEMA" => isolated_schema)
      end

      def verify_ownership!
        verify_resource_identity!
        connection = connect
        row = database_identity(connection)
        observed = Evidence.new(container_id: @container_id, invocation_id: container_label,
          cluster_id: connection.exec("SELECT system_identifier::text FROM pg_control_system()").getvalue(0, 0),
          database: @database, database_oid: row.fetch("oid"), database_owner: row.fetch("owner"),
          database_marker: row.fetch("marker"), host: "127.0.0.1", port: container_port)
        connection.close
        evidence.verify!(observed)
      rescue PG::Error, KeyError => error
        raise OwnershipMismatch, "cleanup ownership could not be proven: #{error.class}"
      end


      def refresh_database_ownership!
        verify_resource_identity!
        connection = connect
        cluster_id = connection.exec("SELECT system_identifier::text FROM pg_control_system()").getvalue(0, 0)
        raise OwnershipMismatch, "cluster changed during authorized preparation" unless cluster_id == evidence.cluster_id
        row = database_identity(connection)
        raise OwnershipMismatch, "database owner changed during authorized preparation" unless row.fetch("owner") == @username
        connection.exec("COMMENT ON DATABASE #{PG::Connection.quote_ident(@database)} IS #{connection.escape_literal(@database_marker)}")
        row = database_identity(connection)
        @evidence = evidence.with(database_oid: row.fetch("oid"), database_marker: row.fetch("marker"))
        connection.close
        write_manifest("state" => "prepared")
        verify_ownership!
      end

      def verify_prepared_governance_policy_history!
        verify_ownership!
        connection = prepared_database_connection
        rows = connection.exec(<<~SQL).map { |row| [ row.fetch("version"), row.fetch("status") ] }
          SELECT version, status
          FROM public.owner_governance_policies
          ORDER BY effective_from, version
        SQL
        expected = [ [ "provisional-v1", "retired" ], [ "qualified-majority-v2", "approved" ] ]
        integrity = connection.exec(<<~SQL).first
          SELECT
            COUNT(*)::integer AS total_rows,
            COUNT(DISTINCT version)::integer AS distinct_versions,
            BOOL_AND(jsonb_typeof(rules) = 'object' AND rules <> '{}'::jsonb) AS rules_are_objects,
            BOOL_AND(effective_from IS NOT NULL AND created_at IS NOT NULL AND updated_at IS NOT NULL) AS timestamps_present,
            (SELECT effective_from < retired_at
             FROM public.owner_governance_policies
             WHERE version = 'provisional-v1') AS provisional_timeline_valid,
            (SELECT retired_at = (SELECT effective_from
                                  FROM public.owner_governance_policies
                                  WHERE version = 'qualified-majority-v2')
             FROM public.owner_governance_policies
             WHERE version = 'provisional-v1') AS policy_transition_is_contiguous
          FROM public.owner_governance_policies
        SQL
        canonical = rows == expected &&
          integrity.fetch("total_rows").to_i == 2 &&
          integrity.fetch("distinct_versions").to_i == 2 &&
          integrity.fetch("rules_are_objects") == "t" &&
          integrity.fetch("timestamps_present") == "t" &&
          integrity.fetch("provisional_timeline_valid") == "t" &&
          integrity.fetch("policy_transition_is_contiguous") == "t"
        return true if canonical

        raise Error,
          "disposable database governance policy history is not canonical: expected #{expected.inspect}, got #{rows.inspect}, integrity=#{integrity.inspect}"
      ensure
        connection&.close
      end

      def cleanup!
        verify_ownership!
        connection = connect
        connection.exec("DROP DATABASE #{PG::Connection.quote_ident(@database)} WITH (FORCE)")
        connection.close
        inspect_container!
        @commands.run!("docker", "stop", "--time", "10", @container_id)
        @commands.run!("docker", "rm", @container_id)
        FileUtils.remove_entry_secure(@directory)
        true
      rescue StandardError => error
        write_manifest("state" => "cleanup_refused", "error" => error.message)
        raise
      end

      private

      def database_selector?(name)
        name.start_with?("PG") || name.start_with?("POSTGRES_") || name.match?(/(?:\A|_)DATABASE_URL(?:_FILE)?\z/) ||
          %w[AFTER_FOUR_DATABASE_MODE AFTER_FOUR_PROCESS_ROLE MIGRATION_OBJECT_OWNER_ROLE].include?(name)
      end

      def container_port
        match = @commands.capture!("docker", "port", @container_id, "5432/tcp").match(/\A127\.0\.0\.1:(\d+)\z/)
        raise Error, "isolated PostgreSQL port is not loopback-only" unless match
        Integer(match[1], 10)
      end

      def container_label
        @commands.capture!("docker", "inspect", "--format", "{{index .Config.Labels \"#{LABEL}\"}}", @container_id)
      end

      def inspect_container!
        id = @commands.capture!("docker", "inspect", "--format", "{{.Id}}", @container_id)
        raise OwnershipMismatch, "container identity changed" unless id == @container_id
        raise OwnershipMismatch, "container ownership label changed" unless container_label == @invocation_id
        raise OwnershipMismatch, "container endpoint changed" unless container_port == @port
      end

      def verify_resource_identity! = inspect_container!

      def wait_for_postgres
        deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + 60
        loop do
          return connect
        rescue PG::Error
          raise Error, "isolated PostgreSQL did not become ready" if Process.clock_gettime(Process::CLOCK_MONOTONIC) >= deadline
          sleep 0.2
        end
      end

      def connect
        PG.connect(host: "127.0.0.1", port: @port, user: @username, password: @password,
          dbname: "postgres", connect_timeout: 3)
      end

      def prepared_database_connection
        PG.connect(host: "127.0.0.1", port: @port, user: @username, password: @password,
          dbname: @database, connect_timeout: 3)
      end

      def database_identity(connection)
        result = connection.exec_params("SELECT d.oid::text AS oid, r.rolname AS owner, COALESCE(shobj_description(d.oid, 'pg_database'), '') AS marker FROM pg_database d JOIN pg_roles r ON r.oid = d.datdba WHERE d.datname = $1", [ @database ])
        raise OwnershipMismatch, "owned database is absent" unless result.ntuples == 1
        result[0]
      end

      def authorization_path = File.join(@directory, "authorization.json")

      def write_authorization
        private_file("authorization.json", JSON.generate("version" => 1, "mode" => "runner",
          "invocation_id" => @invocation_id, "database" => @database, "host" => "127.0.0.1",
          "port" => @port, "username" => @username,
          "token_sha256" => Digest::SHA256.hexdigest(@authorization_token)))
      end

      def write_manifest(extra)
        private_file("recovery.json", JSON.pretty_generate({ "version" => 1, "container_id" => @container_id,
          "invocation_id" => @invocation_id, "host" => "127.0.0.1", "port" => @port,
          "username" => @username, "password" => @password, "database" => @database,
          "database_marker" => @database_marker, "cluster_id" => evidence&.cluster_id,
          "database_oid" => evidence&.database_oid }.merge(extra)))
      end

      def private_file(name, contents)
        path = File.join(@directory, name)
        File.open(path, File::WRONLY | File::CREAT | File::TRUNC, 0o600) { |file| file.write(contents) }
        File.chmod(0o600, path)
        path
      end

      def safe_remove_uninitialized_container
        return unless @container_id && container_label == @invocation_id
        @commands.capture!("docker", "rm", "--force", @container_id)
        FileUtils.remove_entry_secure(@directory) if File.directory?(@directory)
      rescue StandardError
        warn "Initialization cleanup refused; recovery evidence: #{@manifest_path}"
      end
    end

    class LocalPostgres < DockerPostgres
      def create!
        @commands.capture!("initdb", "--version").match?(/ 18\./) || raise(Error, "PostgreSQL 18 initdb is required")
        @data_directory = File.join(@directory, "postgres-data")
        password_path = private_file("postgres-password", @password)
        @commands.run!("initdb", "--pgdata", @data_directory, "--username", @username,
          "--pwfile", password_path, "--auth", "scram-sha-256", "--encoding", "UTF8", "--no-locale")
        @port = available_loopback_port
        File.open(File.join(@data_directory, "postgresql.conf"), "a", 0o600) do |file|
          file.puts "listen_addresses = '127.0.0.1'"
          file.puts "port = #{@port}"
          file.puts "unix_socket_directories = ''"
        end
        @container_id = "local:#{File.realpath(@data_directory)}"
        write_manifest("state" => "cluster_initialized", "adapter" => "local_postgresql")
        @commands.run!("pg_ctl", "--pgdata", @data_directory, "--log", File.join(@directory, "postgres.log"), "--wait", "start")
        connection = wait_for_postgres
        cluster_id = connection.exec("SELECT system_identifier::text FROM pg_control_system()").getvalue(0, 0)
        connection.exec("CREATE DATABASE #{PG::Connection.quote_ident(@database)} OWNER #{PG::Connection.quote_ident(@username)}")
        connection.exec("COMMENT ON DATABASE #{PG::Connection.quote_ident(@database)} IS #{connection.escape_literal(@database_marker)}")
        row = database_identity(connection)
        @evidence = Evidence.new(container_id: @container_id, invocation_id: @invocation_id, cluster_id:,
          database: @database, database_oid: row.fetch("oid"), database_owner: row.fetch("owner"),
          database_marker: row.fetch("marker"), host: "127.0.0.1", port: @port)
        connection.close
        write_authorization
        write_manifest("state" => "ready", "adapter" => "local_postgresql")
        verify_ownership!
        self
      rescue StandardError
        safe_stop_uninitialized_cluster unless evidence
        raise
      end

      def verify_ownership!
        verify_resource_identity!
        connection = connect
        row = database_identity(connection)
        observed = Evidence.new(container_id: @container_id, invocation_id: @invocation_id,
          cluster_id: connection.exec("SELECT system_identifier::text FROM pg_control_system()").getvalue(0, 0),
          database: @database, database_oid: row.fetch("oid"), database_owner: row.fetch("owner"),
          database_marker: row.fetch("marker"), host: "127.0.0.1", port: @port)
        connection.close
        evidence.verify!(observed)
      rescue PG::Error, Errno::ENOENT, Errno::ESRCH, ArgumentError, KeyError => error
        raise OwnershipMismatch, "cleanup ownership could not be proven: #{error.class}"
      end

      def cleanup!
        verify_ownership!
        connection = connect
        connection.exec("DROP DATABASE #{PG::Connection.quote_ident(@database)} WITH (FORCE)")
        connection.close
        verify_ownership_after_drop!
        @commands.run!("pg_ctl", "--pgdata", @data_directory, "--mode", "fast", "--wait", "stop")
        FileUtils.remove_entry_secure(@directory)
        true
      rescue StandardError => error
        write_manifest("state" => "cleanup_refused", "adapter" => "local_postgresql", "error" => error.message)
        raise
      end

      private

      def verify_resource_identity!
        raise OwnershipMismatch, "cluster data directory changed" unless @container_id == "local:#{File.realpath(@data_directory)}"
        pid = Integer(File.read(File.join(@data_directory, "postmaster.pid")).lines.first, 10)
        Process.kill(0, pid)
      end

      def available_loopback_port
        server = TCPServer.new("127.0.0.1", 0)
        server.local_address.ip_port
      ensure
        server&.close
      end

      def verify_ownership_after_drop!
        connection = connect
        cluster_id = connection.exec("SELECT system_identifier::text FROM pg_control_system()").getvalue(0, 0)
        raise OwnershipMismatch, "cluster identity changed after database removal" unless cluster_id == evidence.cluster_id
        count = connection.exec_params("SELECT count(*) FROM pg_database WHERE datname = $1", [ @database ]).getvalue(0, 0)
        connection.close
        raise OwnershipMismatch, "owned database still exists after removal" unless count == "0"
      end

      def safe_stop_uninitialized_cluster
        pid_path = File.join(@data_directory.to_s, "postmaster.pid")
        @commands.capture!("pg_ctl", "--pgdata", @data_directory, "--mode", "immediate", "--wait", "stop") if File.exist?(pid_path)
        FileUtils.remove_entry_secure(@directory) if File.directory?(@directory)
      rescue StandardError
        warn "Initialization cleanup refused; recovery evidence: #{@manifest_path}"
      end
    end

    module_function

    def run!(test_arguments:, command: nil)
      commands = Commands.new
      environment = begin
        commands.capture!("docker", "version", "--format", "{{.Server.Version}}")
        DockerPostgres.create!(commands:)
      rescue Error, Errno::ENOENT
        LocalPostgres.create!(commands:)
      end
      supervisor = ChildSupervisor.new
      backend_root = File.expand_path("../..", __dir__)
      supervisor.install
      begin
        # Load the reviewable structure without rewriting it, then apply migrations
        # added after the dump. `db:test:prepare` leaves a new migration pending,
        # while `db:prepare` can rewrite SCHEMA and strip data-only evidence rows.
        # Keeping these operations separate preserves both the committed dump and
        # the disposable runner's governance fixture contract.
        schema_load = supervisor.run(
          environment.preparation_environment,
          [ "bundle", "exec", "bin/rails", "db:schema:load" ],
          chdir: backend_root
        )
        raise Error, "isolated database schema load failed" unless schema_load.success?
        migrate = supervisor.run(
          environment.preparation_environment,
          [ "bundle", "exec", "bin/rails", "db:migrate" ],
          chdir: backend_root
        )
        raise Error, "isolated database migration failed" unless migrate.success?
        environment.refresh_database_ownership!
        environment.verify_prepared_governance_policy_history!
        status = supervisor.run(environment.child_environment, command || [ "bundle", "exec", "rspec", *test_arguments ], chdir: backend_root)
        raise Error, "test child was interrupted by #{supervisor.received_signal}" if supervisor.received_signal
        status.exitstatus || 1
      ensure
        supervisor.restore
        environment.cleanup!
      end
    rescue StandardError => error
      warn error.message
      warn "Recovery evidence retained at #{environment.manifest_path}" if environment && File.exist?(environment.manifest_path)
      1
    end
  end
end
