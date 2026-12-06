require "digest"
require "json"
require "openssl"

module AfterFour
  module TestDatabaseSafety
    class UnsafeConfigurationError < StandardError; end

    FORENSIC_DATABASE = "after_four_test"
    EXECUTION_MODES = %w[runner runner_child ci ci_child].freeze
    RUNNER_ID_PATTERN = /\A[0-9a-f]{24}\z/
    CI_NUMBER_PATTERN = /\A[1-9][0-9]*\z/
    CI_JOBS = %w[backend browser].freeze
    LIBPQ_SELECTORS = %w[
      PGDATABASE PGHOST PGHOSTADDR PGPASSFILE PGPASSWORD PGPORT PGSERVICE
      PGSERVICEFILE PGUSER
    ].freeze

    module_function

    def verify_boot!(environment: ENV, arguments: ARGV)
      return :not_applicable unless test_database_operation?(environment, arguments)

      unless environment.fetch("RAILS_ENV", "") == "test"
        raise UnsafeConfigurationError, "RAILS_ENV must be test for authorized test database operations"
      end
      reject_database_url_overrides!(environment)
      reject_role_overrides!(environment)
      reject_libpq_selectors!(environment)
      if environment["POSTGRES_DATABASE"].to_s.match?(/\S/)
        raise UnsafeConfigurationError, "POSTGRES_DATABASE must be unset for tests"
      end

      mode = environment.fetch("AFTER_FOUR_TEST_DATABASE_MODE", "")
      if mode.empty?
        raise UnsafeConfigurationError, "test database execution mode is required"
      end
      unless EXECUTION_MODES.include?(mode)
        raise UnsafeConfigurationError, "test database execution mode must be runner, runner_child, ci, or ci_child"
      end

      database = require_value!(environment, "POSTGRES_TEST_DATABASE")
      if database == FORENSIC_DATABASE
        raise UnsafeConfigurationError, "forensic database is protected and cannot be a test target"
      end
      if database.bytesize > 63
        raise UnsafeConfigurationError, "test database identifiers must be 63 bytes or fewer"
      end

      case mode
      when "runner" then verify_runner!(environment)
      when "runner_child" then verify_runner_child!(environment)
      when "ci" then verify_ci!(environment)
      when "ci_child" then verify_ci_child!(environment)
      end
      mode.to_sym
    end

    def verify_active_record_configuration!(configuration, environment: ENV)
      verify_boot!(environment:, arguments: [])
      expected = {
        adapter: "postgresql",
        host: environment.fetch("POSTGRES_HOST"),
        port: Integer(environment.fetch("POSTGRES_PORT"), 10),
        username: environment.fetch("POSTGRES_USER"),
        database: environment.fetch("POSTGRES_TEST_DATABASE")
      }

      expected.each do |key, value|
        actual = configuration.fetch(key).then do |candidate|
          key == :port ? Integer(candidate.to_s, 10) : candidate.to_s
        end
        next if actual == value

        raise UnsafeConfigurationError, "Active Record #{key} does not match validated target"
      end
      true
    rescue KeyError, ArgumentError
      raise UnsafeConfigurationError, "Active Record test configuration is incomplete"
    end

    def test_database_operation?(environment, arguments)
      effective_environment = environment["RAILS_ENV"].to_s.empty? ? environment["RACK_ENV"] : environment["RAILS_ENV"]
      return true if effective_environment == "test"

      arguments.any? do |argument|
        argument.start_with?("db:test:") || argument.match?(/\Adb:[a-z0-9_:]+:all\z/)
      end
    end

    def verify_runner!(environment)
      invocation_id, authorization, token = verify_runner_authorization_context!(environment)
      expected_database = "after_four_test_run_#{invocation_id}"
      require_value!(environment, "POSTGRES_TEST_DATABASE", expected: expected_database, label: "runner database target")
      verify_authorization_token!(authorization, token)
    end

    def verify_runner_child!(environment)
      _, authorization, token = verify_runner_authorization_context!(environment)
      verify_authorization_token!(authorization, token)
      database = require_value!(environment, "POSTGRES_TEST_DATABASE")
      unless database.match?(/\Aafter_four_migration_evidence_test_[a-zA-Z0-9_]+\z/)
        raise UnsafeConfigurationError, "runner child database target is not delegated"
      end
      signature = require_value!(environment, "AFTER_FOUR_TEST_DELEGATION_SHA256")
      expected = OpenSSL::HMAC.hexdigest("SHA256", token, database)
      unless secure_equal?(signature, expected)
        raise UnsafeConfigurationError, "runner child database delegation does not match"
      end
    end

    def verify_ci!(environment)
      verify_ci_context!(environment)
      expected_database = "after_four_test_ci_#{environment.fetch('AFTER_FOUR_TEST_CI_JOB')}_#{environment.fetch('GITHUB_RUN_ID')}_#{environment.fetch('GITHUB_RUN_ATTEMPT')}"
      require_value!(environment, "POSTGRES_TEST_DATABASE", expected: expected_database, label: "CI database target")
    end

    def verify_ci_child!(environment)
      verify_ci_context!(environment)
      database = require_value!(environment, "POSTGRES_TEST_DATABASE")
      unless database.match?(/\Aafter_four_migration_evidence_test_[a-zA-Z0-9_]+\z/)
        raise UnsafeConfigurationError, "CI child database target is not delegated"
      end
    end

    def verify_ci_context!(environment)
      require_value!(environment, "CI", expected: "true")
      require_value!(environment, "GITHUB_ACTIONS", expected: "true")
      run_id = require_value!(environment, "GITHUB_RUN_ID")
      attempt = require_value!(environment, "GITHUB_RUN_ATTEMPT")
      unless run_id.match?(CI_NUMBER_PATTERN) && attempt.match?(CI_NUMBER_PATTERN)
        raise UnsafeConfigurationError, "GitHub Actions run identity is invalid"
      end

      job = require_value!(environment, "AFTER_FOUR_TEST_CI_JOB")
      raise UnsafeConfigurationError, "CI test job is invalid" unless CI_JOBS.include?(job)

      require_value!(environment, "POSTGRES_HOST", expected: "127.0.0.1", label: "CI host")
      require_value!(environment, "POSTGRES_PORT", expected: "5432", label: "CI port")
      require_value!(environment, "POSTGRES_USER", expected: "postgres", label: "CI database user")
      require_value!(environment, "POSTGRES_PASSWORD")
    end


    def verify_runner_authorization_context!(environment)
      invocation_id = require_value!(environment, "AFTER_FOUR_TEST_INVOCATION_ID")
      raise UnsafeConfigurationError, "runner invocation identifier is invalid" unless invocation_id.match?(RUNNER_ID_PATTERN)
      require_value!(environment, "POSTGRES_HOST", expected: "127.0.0.1", label: "runner host")
      port = parse_port!(environment)
      username = "after_four_runner_#{invocation_id[0, 12]}"
      require_value!(environment, "POSTGRES_USER", expected: username, label: "runner database user")
      require_value!(environment, "POSTGRES_PASSWORD")
      authorization = read_authorization!(environment)
      token = require_value!(environment, "AFTER_FOUR_TEST_AUTHORIZATION_TOKEN")
      expected_authorization = {
        "version" => 1,
        "mode" => "runner",
        "invocation_id" => invocation_id,
        "database" => "after_four_test_run_#{invocation_id}",
        "host" => "127.0.0.1",
        "port" => port,
        "username" => username
      }
      expected_authorization.each do |key, value|
        unless authorization[key] == value
          raise UnsafeConfigurationError, "runner authorization #{key} does not match validated target"
        end
      end
      [ invocation_id, authorization, token ]
    end

    def verify_authorization_token!(authorization, token)
      unless secure_equal?(authorization.fetch("token_sha256", ""), Digest::SHA256.hexdigest(token))
        raise UnsafeConfigurationError, "runner authorization token does not match"
      end
    end

    def read_authorization!(environment)
      path = require_value!(environment, "AFTER_FOUR_TEST_AUTHORIZATION_FILE")
      stat = File.lstat(path)
      unless stat.file? && !stat.symlink? && stat.uid == Process.uid
        raise UnsafeConfigurationError, "runner authorization file ownership is invalid"
      end
      unless stat.mode & 0o777 == 0o600
        raise UnsafeConfigurationError, "runner authorization file must have mode 0600"
      end
      JSON.parse(File.read(path, mode: "r:UTF-8"))
    rescue Errno::ENOENT, Errno::EACCES, JSON::ParserError
      raise UnsafeConfigurationError, "runner authorization file is unavailable or invalid"
    end

    def reject_database_url_overrides!(environment)
      override = environment.keys.find do |name|
        name.match?(/(?:\A|_)DATABASE_URL(?:_FILE)?\z/) && environment[name].to_s.match?(/\S/)
      end
      raise UnsafeConfigurationError, "#{override} must be unset for tests" if override
    end

    def reject_role_overrides!(environment)
      %w[AFTER_FOUR_DATABASE_MODE AFTER_FOUR_PROCESS_ROLE MIGRATION_OBJECT_OWNER_ROLE].each do |name|
        raise UnsafeConfigurationError, "#{name} must be unset for tests" if environment[name].to_s.match?(/\S/)
      end
    end

    def reject_libpq_selectors!(environment)
      LIBPQ_SELECTORS.each do |name|
        raise UnsafeConfigurationError, "#{name} must be unset for tests" if environment[name].to_s.match?(/\S/)
      end
    end

    def parse_port!(environment)
      port = Integer(require_value!(environment, "POSTGRES_PORT"), 10)
      raise ArgumentError unless port.between?(1024, 65_535)

      port
    rescue ArgumentError
      raise UnsafeConfigurationError, "PostgreSQL port must be an integer between 1024 and 65535"
    end

    def require_value!(environment, name, expected: nil, label: name)
      value = environment.fetch(name, "").to_s
      raise UnsafeConfigurationError, "#{label} is required" unless value.match?(/\S/)
      if expected && value != expected
        raise UnsafeConfigurationError, "#{label} does not match validated target"
      end

      value
    end

    def secure_equal?(left, right)
      return false unless left.bytesize == right.bytesize

      left.bytes.zip(right.bytes).reduce(0) { |difference, (a, b)| difference | (a ^ b) }.zero?
    end
  end
end
