require "spec_helper"
require "open3"
require "pathname"
require "tmpdir"

RSpec.describe "production container entrypoint" do
  let(:entrypoint) { Pathname.new(__dir__).join("../../bin/container-entrypoint").expand_path }

  it "loads only the runtime database and Rails secrets without printing them" do
    Dir.mktmpdir("after-four-entrypoint") do |directory|
      database_url = "postgresql://runtime:proof@database/after_four"
      secret_key_base = "proof-secret-key-base"
      database_file = write_secret(directory, "database_url", database_url)
      key_file = write_secret(directory, "secret_key_base", secret_key_base)
      environment = {
        "RAILS_ENV" => "production",
        "AFTER_FOUR_DATABASE_MODE" => "runtime",
        "RUNTIME_DATABASE_URL_FILE" => database_file,
        "SECRET_KEY_BASE_FILE" => key_file,
        "EXPECTED_DATABASE_URL" => database_url,
        "EXPECTED_SECRET_KEY_BASE" => secret_key_base
      }

      output, error, status = Open3.capture3(
        environment,
        "sh",
        entrypoint.to_s,
        "sh",
        "-c",
          '[ "$RUNTIME_DATABASE_URL" = "$EXPECTED_DATABASE_URL" ] && ' \
          '[ -z "${IDENTITY_AUTHENTICATION_DATABASE_URL:-}" ] && ' \
          '[ "$SECRET_KEY_BASE" = "$EXPECTED_SECRET_KEY_BASE" ]'
      )

      expect(status).to be_success
      expect(output).to be_empty
      expect(error).to be_empty
    end
  end


  it "loads only the Identity credential for the authentication process" do
    Dir.mktmpdir("after-four-entrypoint") do |directory|
      identity_url = "postgresql://identity-authentication:proof@database/after_four"
      identity_file = write_secret(directory, "identity", identity_url)
      key_file = write_secret(directory, "key", "proof-key")

      result = run_entrypoint(
        {
          "RAILS_ENV" => "production",
          "AFTER_FOUR_DATABASE_MODE" => "authentication",
          "IDENTITY_AUTHENTICATION_DATABASE_URL_FILE" => identity_file,
          "SECRET_KEY_BASE_FILE" => key_file,
          "EXPECTED_URL" => identity_url
        },
        command: '[ "$IDENTITY_AUTHENTICATION_DATABASE_URL" = "$EXPECTED_URL" ] && ' \
          '[ -z "${RUNTIME_DATABASE_URL:-}" ]'
      )

      expect(result.last).to be_success
      expect(result.first).to be_empty
      expect(result[1]).to be_empty
    end
  end

  it "loads only the Preparation intake worker credential" do
    Dir.mktmpdir("after-four-entrypoint") do |directory|
      worker_url = "postgresql://preparation-worker:proof@database/after_four"
      worker_file = write_secret(directory, "preparation-worker", worker_url)
      key_file = write_secret(directory, "key", "proof-key")

      result = run_entrypoint(
        {
          "RAILS_ENV" => "production",
          "AFTER_FOUR_DATABASE_MODE" => "preparation_worker",
          "PREPARATION_WORKER_DATABASE_URL_FILE" => worker_file,
          "SECRET_KEY_BASE_FILE" => key_file,
          "EXPECTED_URL" => worker_url
        },
        command: '[ "$PREPARATION_WORKER_DATABASE_URL" = "$EXPECTED_URL" ] && ' \
          '[ -z "${RUNTIME_DATABASE_URL:-}${IDENTITY_AUTHENTICATION_DATABASE_URL:-}" ]'
      )

      expect(result.last).to be_success
      expect(result.first).to be_empty
      expect(result[1]).to be_empty
    end
  end

  it "loads only the selected migration or provisioning credential class" do
    Dir.mktmpdir("after-four-entrypoint") do |directory|
      migration_file = write_secret(directory, "migration", "postgresql://migration")
      provisioning_file = write_secret(directory, "provisioning", "postgresql://provisioning")
      key_file = write_secret(directory, "key", "proof-key")

      migration = run_entrypoint(
        {
          "RAILS_ENV" => "production",
          "AFTER_FOUR_DATABASE_MODE" => "migration",
          "MIGRATION_DATABASE_URL_FILE" => migration_file,
          "MIGRATION_OBJECT_OWNER_ROLE" => "after_four_object_owner",
          "SECRET_KEY_BASE_FILE" => key_file,
          "EXPECTED_URL" => "postgresql://migration"
        },
        command: '[ "$MIGRATION_DATABASE_URL" = "$EXPECTED_URL" ] && ' \
          '[ "$PGOPTIONS" = "-c role=after_four_object_owner" ]'
      )
      provisioning = run_entrypoint(
        {
          "RAILS_ENV" => "production",
          "AFTER_FOUR_DATABASE_MODE" => "provisioning",
          "PROVISIONING_DATABASE_URL_FILE" => provisioning_file,
          "EXPECTED_URL" => "postgresql://provisioning"
        },
        command: '[ "$PROVISIONING_DATABASE_URL" = "$EXPECTED_URL" ]'
      )

      expect(migration.last).to be_success
      expect(provisioning.last).to be_success
    end
  end

  it "rejects ambiguous, empty, and multiline secret inputs" do
    Dir.mktmpdir("after-four-entrypoint") do |directory|
      valid_key = write_secret(directory, "key", "proof-key")
      identity_authentication =
        write_secret(directory, "identity-authentication", "postgresql://identity-authentication")
      empty_database = write_secret(directory, "empty", "")
      multiline_database = write_secret(directory, "multiline", "first\nsecond\n")

      ambiguous = run_entrypoint(
        {
          "RAILS_ENV" => "production",
          "AFTER_FOUR_DATABASE_MODE" => "authentication",
          "IDENTITY_AUTHENTICATION_DATABASE_URL" => "postgresql://inline",
          "IDENTITY_AUTHENTICATION_DATABASE_URL_FILE" => identity_authentication,
          "SECRET_KEY_BASE_FILE" => valid_key
        }
      )
      empty = run_entrypoint(
        {
          "RAILS_ENV" => "production",
          "AFTER_FOUR_DATABASE_MODE" => "runtime",
          "RUNTIME_DATABASE_URL_FILE" => empty_database,
          "SECRET_KEY_BASE_FILE" => valid_key
        }
      )
      multiline = run_entrypoint(
        {
          "RAILS_ENV" => "production",
          "AFTER_FOUR_DATABASE_MODE" => "runtime",
          "RUNTIME_DATABASE_URL_FILE" => multiline_database,
          "SECRET_KEY_BASE_FILE" => valid_key
        }
      )

      expect(ambiguous.last.exitstatus).to eq(78)
      expect(ambiguous[1]).to include("set only one")
      expect(empty.last.exitstatus).to eq(78)
      expect(empty[1]).to include("is empty")
      expect(multiline.last.exitstatus).to eq(78)
      expect(multiline[1]).to include("exactly one line")
    end
  end

  private

  def write_secret(directory, name, value)
    path = File.join(directory, name)
    File.write(path, value, mode: "w", perm: 0o600)
    path
  end

  def run_entrypoint(environment, command: "true")
    Open3.capture3(environment, "sh", entrypoint.to_s, "sh", "-c", command)
  end
end
