require "spec_helper"
require "digest"
require "json"
require "openssl"
require "tmpdir"
require_relative "../../../lib/after_four/test_database_safety"

RSpec.describe AfterFour::TestDatabaseSafety do
  RUNNER_ID = "a1b2c3d4e5f60718293a4b5c"

  def with_runner_environment(overrides = {})
    Dir.mktmpdir("after-four-safety-spec-") do |directory|
      token = "runner-secret"
      authorization_path = File.join(directory, "authorization.json")
      payload = {
        "version" => 1,
        "mode" => "runner",
        "invocation_id" => RUNNER_ID,
        "database" => "after_four_test_run_#{RUNNER_ID}",
        "host" => "127.0.0.1",
        "port" => 45_321,
        "username" => "after_four_runner_#{RUNNER_ID[0, 12]}",
        "token_sha256" => Digest::SHA256.hexdigest(token)
      }
      File.write(authorization_path, JSON.generate(payload))
      File.chmod(0o600, authorization_path)

      environment = {
        "RAILS_ENV" => "test",
        "AFTER_FOUR_TEST_DATABASE_MODE" => "runner",
        "AFTER_FOUR_TEST_INVOCATION_ID" => RUNNER_ID,
        "AFTER_FOUR_TEST_AUTHORIZATION_FILE" => authorization_path,
        "AFTER_FOUR_TEST_AUTHORIZATION_TOKEN" => token,
        "POSTGRES_HOST" => "127.0.0.1",
        "POSTGRES_PORT" => "45321",
        "POSTGRES_USER" => "after_four_runner_#{RUNNER_ID[0, 12]}",
        "POSTGRES_PASSWORD" => "database-secret",
        "POSTGRES_TEST_DATABASE" => "after_four_test_run_#{RUNNER_ID}"
      }.merge(overrides)
      yield environment
    end
  end

  def ci_environment(overrides = {})
    {
      "RAILS_ENV" => "test",
      "CI" => "true",
      "GITHUB_ACTIONS" => "true",
      "GITHUB_RUN_ID" => "123456789",
      "GITHUB_RUN_ATTEMPT" => "2",
      "AFTER_FOUR_TEST_DATABASE_MODE" => "ci",
      "AFTER_FOUR_TEST_CI_JOB" => "backend",
      "POSTGRES_HOST" => "127.0.0.1",
      "POSTGRES_PORT" => "5432",
      "POSTGRES_USER" => "postgres",
      "POSTGRES_PASSWORD" => "ci-secret",
      "POSTGRES_TEST_DATABASE" => "after_four_test_ci_backend_123456789_2"
    }.merge(overrides)
  end

  it "accepts runner-owned configuration with a private authorization file" do
    with_runner_environment do |environment|
      expect(described_class.verify_boot!(environment:, arguments: [])).to eq(:runner)
    end
  end

  it "accepts the exact GitHub Actions job-local CI configuration" do
    expect(described_class.verify_boot!(environment: ci_environment, arguments: [])).to eq(:ci)
  end

  it "accepts a runner child database with an invocation-bound delegation" do
    child_database = "after_four_migration_evidence_test_123_abcdef"
    with_runner_environment(
      "AFTER_FOUR_TEST_DATABASE_MODE" => "runner_child",
      "POSTGRES_TEST_DATABASE" => child_database,
      "AFTER_FOUR_TEST_DELEGATION_SHA256" => OpenSSL::HMAC.hexdigest("SHA256", "runner-secret", child_database)
    ) do |environment|
      expect(described_class.verify_boot!(environment:, arguments: [])).to eq(:runner_child)
    end
  end

  it "rejects a runner child database with a replayed delegation" do
    with_runner_environment(
      "AFTER_FOUR_TEST_DATABASE_MODE" => "runner_child",
      "POSTGRES_TEST_DATABASE" => "after_four_migration_evidence_test_123_replacement",
      "AFTER_FOUR_TEST_DELEGATION_SHA256" => OpenSSL::HMAC.hexdigest(
        "SHA256", "runner-secret", "after_four_migration_evidence_test_123_original"
      )
    ) do |environment|
      expect do
        described_class.verify_boot!(environment:, arguments: [])
      end.to raise_error(described_class::UnsafeConfigurationError, /delegation does not match/)
    end
  end

  it "accepts a CI child database only inside the validated job context" do
    environment = ci_environment(
      "AFTER_FOUR_TEST_DATABASE_MODE" => "ci_child",
      "POSTGRES_TEST_DATABASE" => "after_four_migration_evidence_test_123_abcdef"
    )
    expect(described_class.verify_boot!(environment:, arguments: [])).to eq(:ci_child)
  end

  it "rejects a CI child database outside the delegated namespace" do
    environment = ci_environment(
      "AFTER_FOUR_TEST_DATABASE_MODE" => "ci_child",
      "POSTGRES_TEST_DATABASE" => "after_four_test_ci_backend_123456789_2"
    )
    expect do
      described_class.verify_boot!(environment:, arguments: [])
    end.to raise_error(described_class::UnsafeConfigurationError, /CI child database target is not delegated/)
  end

  it "does not restrict non-test Rails commands that cannot target test" do
    expect(
      described_class.verify_boot!(environment: { "RAILS_ENV" => "development" }, arguments: [ "routes" ])
    ).to eq(:not_applicable)
  end

  it "rejects missing configuration before test boot" do
    expect do
      described_class.verify_boot!(environment: { "RAILS_ENV" => "test" }, arguments: [])
    end.to raise_error(described_class::UnsafeConfigurationError, /execution mode is required/)
  end

  it "rejects the forensic database" do
    with_runner_environment("POSTGRES_TEST_DATABASE" => "after_four_test") do |environment|
      expect do
        described_class.verify_boot!(environment:, arguments: [])
      end.to raise_error(described_class::UnsafeConfigurationError, /forensic database is protected/)
    end
  end

  it "rejects an arbitrary unapproved database name" do
    with_runner_environment("POSTGRES_TEST_DATABASE" => "customer_production") do |environment|
      expect do
        described_class.verify_boot!(environment:, arguments: [])
      end.to raise_error(described_class::UnsafeConfigurationError, /runner database target does not match/)
    end
  end

  it "rejects non-test Rails environments in an authorized execution" do
    with_runner_environment("RAILS_ENV" => "development") do |environment|
      expect do
        described_class.verify_boot!(environment:, arguments: [ "db:test:prepare" ])
      end.to raise_error(described_class::UnsafeConfigurationError, /RAILS_ENV must be test/)
    end
  end

  %w[
    DATABASE_URL RUNTIME_DATABASE_URL MIGRATION_DATABASE_URL
    IDENTITY_AUTHENTICATION_DATABASE_URL PREPARATION_WORKER_DATABASE_URL
    PROVISIONING_DATABASE_URL RESTORE_DATABASE_URL
  ].each do |variable|
    it "rejects #{variable}" do
      with_runner_environment(variable => "postgresql://forbidden.example/database") do |environment|
        expect do
          described_class.verify_boot!(environment:, arguments: [])
        end.to raise_error(described_class::UnsafeConfigurationError, /#{variable} must be unset/)
      end
    end
  end

  %w[PGDATABASE PGHOST PGHOSTADDR PGPASSFILE PGPASSWORD PGPORT PGSERVICE PGSERVICEFILE PGUSER].each do |variable|
    it "rejects inherited libpq selector #{variable}" do
      with_runner_environment(variable => "unexpected") do |environment|
        expect do
          described_class.verify_boot!(environment:, arguments: [])
        end.to raise_error(described_class::UnsafeConfigurationError, /#{variable} must be unset/)
      end
    end
  end

  it "rejects the development database selector" do
    with_runner_environment("POSTGRES_DATABASE" => "after_four_development") do |environment|
      expect do
        described_class.verify_boot!(environment:, arguments: [])
      end.to raise_error(described_class::UnsafeConfigurationError, /POSTGRES_DATABASE must be unset/)
    end
  end

  it "rejects an invalid runner host" do
    with_runner_environment("POSTGRES_HOST" => "database.internal") do |environment|
      expect do
        described_class.verify_boot!(environment:, arguments: [])
      end.to raise_error(described_class::UnsafeConfigurationError, /runner host does not match/)
    end
  end

  it "rejects an invalid port" do
    with_runner_environment("POSTGRES_PORT" => "not-a-port") do |environment|
      expect do
        described_class.verify_boot!(environment:, arguments: [])
      end.to raise_error(described_class::UnsafeConfigurationError, /port must be an integer/)
    end
  end

  it "rejects an unknown execution mode" do
    with_runner_environment("AFTER_FOUR_TEST_DATABASE_MODE" => "manual") do |environment|
      expect do
        described_class.verify_boot!(environment:, arguments: [])
      end.to raise_error(described_class::UnsafeConfigurationError, /execution mode must be runner, runner_child, ci, or ci_child/)
    end
  end

  it "rejects identifiers longer than PostgreSQL permits" do
    with_runner_environment("POSTGRES_TEST_DATABASE" => "after_four_test_run_#{'a' * 50}") do |environment|
      expect do
        described_class.verify_boot!(environment:, arguments: [])
      end.to raise_error(described_class::UnsafeConfigurationError, /63 bytes or fewer/)
    end
  end

  it "protects explicit db:test tasks even when the current environment is development" do
    expect do
      described_class.verify_boot!(
        environment: { "RAILS_ENV" => "development" },
        arguments: [ "db:test:prepare" ]
      )
    end.to raise_error(described_class::UnsafeConfigurationError, /RAILS_ENV must be test/)
  end

  it "rejects authorization files that are not private" do
    with_runner_environment do |environment|
      File.chmod(0o644, environment.fetch("AFTER_FOUR_TEST_AUTHORIZATION_FILE"))
      expect do
        described_class.verify_boot!(environment:, arguments: [])
      end.to raise_error(described_class::UnsafeConfigurationError, /authorization file must have mode 0600/)
    end
  end

  it "rejects an authorization token mismatch" do
    with_runner_environment("AFTER_FOUR_TEST_AUTHORIZATION_TOKEN" => "replacement") do |environment|
      expect do
        described_class.verify_boot!(environment:, arguments: [])
      end.to raise_error(described_class::UnsafeConfigurationError, /authorization token does not match/)
    end
  end

  it "rejects Active Record configuration precedence changes" do
    with_runner_environment do |environment|
      configuration = {
        adapter: "postgresql",
        host: "127.0.0.1",
        port: 45_321,
        username: environment.fetch("POSTGRES_USER"),
        database: "redirected_database"
      }
      expect do
        described_class.verify_active_record_configuration!(configuration, environment:)
      end.to raise_error(described_class::UnsafeConfigurationError, /database does not match validated target/)
    end
  end

  it "accepts Active Record configuration that exactly matches the validated target" do
    with_runner_environment do |environment|
      configuration = {
        adapter: "postgresql",
        host: "127.0.0.1",
        port: 45_321,
        username: environment.fetch("POSTGRES_USER"),
        database: environment.fetch("POSTGRES_TEST_DATABASE")
      }
      expect do
        described_class.verify_active_record_configuration!(configuration, environment:)
      end.not_to raise_error
    end
  end
end
