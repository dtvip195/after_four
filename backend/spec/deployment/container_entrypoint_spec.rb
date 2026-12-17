require "spec_helper"
require "open3"
require "pathname"
require "tmpdir"

RSpec.describe "production container entrypoint" do
  let(:entrypoint) { Pathname.new(__dir__).join("../../bin/container-entrypoint").expand_path }

  it "loads only the runtime database, Rails, notification, and security Redis secrets without printing them" do
    Dir.mktmpdir("after-four-entrypoint") do |directory|
      database_url = "postgresql://runtime:proof@database/after_four"
      secret_key_base = "proof-secret-key-base"
      database_file = write_secret(directory, "database_url", database_url)
      key_file = write_secret(directory, "secret_key_base", secret_key_base)
      active_record_primary_key = "proof-active-record-primary-key"
      active_record_deterministic_key = "proof-active-record-deterministic-key"
      active_record_key_derivation_salt = "proof-active-record-key-derivation-salt"
      active_record_primary_key_file = write_secret(directory, "active-record-primary", active_record_primary_key)
      active_record_deterministic_key_file =
        write_secret(directory, "active-record-deterministic", active_record_deterministic_key)
      active_record_key_derivation_salt_file =
        write_secret(directory, "active-record-salt", active_record_key_derivation_salt)
      platform_root_pin_pepper = "proof-platform-root-pin-pepper"
      platform_root_pin_reset_key = "proof-platform-root-pin-reset-key"
      platform_root_totp_recovery_key = "proof-platform-root-totp-recovery-key"
      platform_root_ingress_signing_key = "proof-platform-root-ingress-signing-key"
      platform_root_ingress_signing_key_file =
        write_secret(directory, "root-ingress-signing", platform_root_ingress_signing_key)
      platform_root_pin_pepper_file = write_secret(directory, "root-pin-pepper", platform_root_pin_pepper)
      platform_root_pin_reset_key_file =
        write_secret(directory, "root-pin-reset", platform_root_pin_reset_key)
      platform_root_totp_recovery_key_file =
        write_secret(directory, "root-totp-recovery", platform_root_totp_recovery_key)
      notification_keys = '{"prod-v1":"YWFhYWFhYWFhYWFhYWFhYWFhYWFhYWFhYWFhYWFhYWE="}'
      notification_digest = "YmJiYmJiYmJiYmJiYmJiYmJiYmJiYmJiYmJiYmJiYmI="
      notification_keys_file = write_secret(directory, "notification_keys", notification_keys)
      notification_digest_file = write_secret(directory, "notification_digest", notification_digest)
      security_redis_url = "redis://:proof@security-rate-limit/0"
      security_redis_file = write_secret(directory, "security_redis_url", security_redis_url)
      environment = {
        "RAILS_ENV" => "production",
        "AFTER_FOUR_DATABASE_MODE" => "runtime",
        "PLATFORM_ROOT_AUTHENTICATION_ENABLED" => "true",
        "RUNTIME_DATABASE_URL_FILE" => database_file,
        "SECRET_KEY_BASE_FILE" => key_file,
        "ACTIVE_RECORD_ENCRYPTION_PRIMARY_KEY_FILE" => active_record_primary_key_file,
        "ACTIVE_RECORD_ENCRYPTION_DETERMINISTIC_KEY_FILE" => active_record_deterministic_key_file,
        "ACTIVE_RECORD_ENCRYPTION_KEY_DERIVATION_SALT_FILE" => active_record_key_derivation_salt_file,
        "PLATFORM_ROOT_INGRESS_SIGNING_KEY_FILE" => platform_root_ingress_signing_key_file,
        "PLATFORM_ROOT_PIN_PEPPER_FILE" => platform_root_pin_pepper_file,
        "PLATFORM_ROOT_PIN_RESET_VERIFIER_KEY_FILE" => platform_root_pin_reset_key_file,
        "PLATFORM_ROOT_TOTP_RECOVERY_VERIFIER_KEY_FILE" => platform_root_totp_recovery_key_file,
        "PLATFORM_NOTIFICATION_CURRENT_KEY_ID" => "prod-v1",
        "PLATFORM_NOTIFICATION_ENCRYPTION_KEYS_FILE" => notification_keys_file,
        "PLATFORM_NOTIFICATION_DIGEST_KEY_FILE" => notification_digest_file,
        "REDIS_SECURITY_URL_FILE" => security_redis_file,
        "PLATFORM_EMAIL_FROM" => "AFTER FOUR <notifications@example.test>",
        "EXPECTED_DATABASE_URL" => database_url,
        "EXPECTED_SECRET_KEY_BASE" => secret_key_base,
        "EXPECTED_ACTIVE_RECORD_PRIMARY_KEY" => active_record_primary_key,
        "EXPECTED_ACTIVE_RECORD_DETERMINISTIC_KEY" => active_record_deterministic_key,
        "EXPECTED_ACTIVE_RECORD_KEY_DERIVATION_SALT" => active_record_key_derivation_salt,
        "EXPECTED_PLATFORM_ROOT_INGRESS_SIGNING_KEY" => platform_root_ingress_signing_key,
        "EXPECTED_PLATFORM_ROOT_PIN_PEPPER" => platform_root_pin_pepper,
        "EXPECTED_PLATFORM_ROOT_PIN_RESET_KEY" => platform_root_pin_reset_key,
        "EXPECTED_PLATFORM_ROOT_TOTP_RECOVERY_KEY" => platform_root_totp_recovery_key,
        "EXPECTED_NOTIFICATION_KEYS" => notification_keys,
        "EXPECTED_NOTIFICATION_DIGEST" => notification_digest,
        "EXPECTED_SECURITY_REDIS_URL" => security_redis_url
      }

      output, error, status = Open3.capture3(
        environment,
        "sh",
        entrypoint.to_s,
        "sh",
        "-c",
          '[ "$RUNTIME_DATABASE_URL" = "$EXPECTED_DATABASE_URL" ] && ' \
          '[ -z "${IDENTITY_AUTHENTICATION_DATABASE_URL:-}" ] && ' \
          '[ "$SECRET_KEY_BASE" = "$EXPECTED_SECRET_KEY_BASE" ] && ' \
          '[ "$ACTIVE_RECORD_ENCRYPTION_PRIMARY_KEY" = "$EXPECTED_ACTIVE_RECORD_PRIMARY_KEY" ] && ' \
          '[ "$ACTIVE_RECORD_ENCRYPTION_DETERMINISTIC_KEY" = "$EXPECTED_ACTIVE_RECORD_DETERMINISTIC_KEY" ] && ' \
          '[ "$ACTIVE_RECORD_ENCRYPTION_KEY_DERIVATION_SALT" = "$EXPECTED_ACTIVE_RECORD_KEY_DERIVATION_SALT" ] && ' \
          '[ "$PLATFORM_ROOT_INGRESS_SIGNING_KEY" = "$EXPECTED_PLATFORM_ROOT_INGRESS_SIGNING_KEY" ] && ' \
          '[ "$PLATFORM_ROOT_PIN_PEPPER" = "$EXPECTED_PLATFORM_ROOT_PIN_PEPPER" ] && ' \
          '[ "$PLATFORM_ROOT_PIN_RESET_VERIFIER_KEY" = "$EXPECTED_PLATFORM_ROOT_PIN_RESET_KEY" ] && ' \
          '[ "$PLATFORM_ROOT_TOTP_RECOVERY_VERIFIER_KEY" = "$EXPECTED_PLATFORM_ROOT_TOTP_RECOVERY_KEY" ] && ' \
          '[ "$PLATFORM_NOTIFICATION_ENCRYPTION_KEYS" = "$EXPECTED_NOTIFICATION_KEYS" ] && ' \
          '[ "$PLATFORM_NOTIFICATION_DIGEST_KEY" = "$EXPECTED_NOTIFICATION_DIGEST" ] && ' \
          '[ "$REDIS_SECURITY_URL" = "$EXPECTED_SECURITY_REDIS_URL" ]'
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
          "REDIS_SECURITY_URL" => "redis://:proof@security-rate-limit/0",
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
          "REDIS_SECURITY_URL" => "redis://:proof@security-rate-limit/0",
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
          "REDIS_SECURITY_URL" => "redis://:proof@security-rate-limit/0",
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

  it "rejects simultaneous inline and file-backed security Redis credentials" do
    Dir.mktmpdir("after-four-entrypoint") do |directory|
      identity_file = write_secret(directory, "identity", "postgresql://identity-authentication")
      key_file = write_secret(directory, "key", "proof-key")
      redis_file = write_secret(directory, "security-redis", "redis://:file@security-rate-limit/0")

      result = run_entrypoint(
        {
          "RAILS_ENV" => "production",
          "AFTER_FOUR_DATABASE_MODE" => "authentication",
          "IDENTITY_AUTHENTICATION_DATABASE_URL_FILE" => identity_file,
          "SECRET_KEY_BASE_FILE" => key_file,
          "REDIS_SECURITY_URL" => "redis://:inline@security-rate-limit/0",
          "REDIS_SECURITY_URL_FILE" => redis_file
        }
      )

      expect(result.last.exitstatus).to eq(78)
      expect(result[1]).to include("set only one of REDIS_SECURITY_URL or REDIS_SECURITY_URL_FILE")
    end
  end

  it "rejects simultaneous inline and file-backed Active Record encryption keys" do
    Dir.mktmpdir("after-four-entrypoint") do |directory|
      identity_file = write_secret(directory, "identity", "postgresql://identity-authentication")
      key_file = write_secret(directory, "key", "proof-key")
      encryption_file = write_secret(directory, "active-record-primary", "file-primary-key")

      result = run_entrypoint(
        {
          "RAILS_ENV" => "production",
          "AFTER_FOUR_DATABASE_MODE" => "authentication",
          "IDENTITY_AUTHENTICATION_DATABASE_URL_FILE" => identity_file,
          "SECRET_KEY_BASE_FILE" => key_file,
          "ACTIVE_RECORD_ENCRYPTION_PRIMARY_KEY" => "inline-primary-key",
          "ACTIVE_RECORD_ENCRYPTION_PRIMARY_KEY_FILE" => encryption_file,
          "REDIS_SECURITY_URL" => "redis://:proof@security-rate-limit/0"
        }
      )

      expect(result.last.exitstatus).to eq(78)
      expect(result[1]).to include(
        "set only one of ACTIVE_RECORD_ENCRYPTION_PRIMARY_KEY or ACTIVE_RECORD_ENCRYPTION_PRIMARY_KEY_FILE"
      )
    end
  end

  it "rejects Platform Root secrets in a process without Root authentication capability" do
    Dir.mktmpdir("after-four-entrypoint") do |directory|
      identity_file = write_secret(directory, "identity", "postgresql://identity-authentication")
      key_file = write_secret(directory, "key", "proof-key")

      result = run_entrypoint(
        {
          "RAILS_ENV" => "production",
          "AFTER_FOUR_DATABASE_MODE" => "authentication",
          "PLATFORM_ROOT_AUTHENTICATION_ENABLED" => "false",
          "PLATFORM_ROOT_PIN_PEPPER" => "must-not-be-mounted",
          "IDENTITY_AUTHENTICATION_DATABASE_URL_FILE" => identity_file,
          "SECRET_KEY_BASE_FILE" => key_file,
          "REDIS_SECURITY_URL" => "redis://:proof@security-rate-limit/0"
        }
      )

      expect(result.last.exitstatus).to eq(78)
      expect(result[1]).to include(
        "a process without Platform Root authentication must not receive Platform Root secrets"
      )
    end
  end

  private

  def write_secret(directory, name, value)
    path = File.join(directory, name)
    File.write(path, value, mode: "w", perm: 0o600)
    path
  end

  def run_entrypoint(environment, command: "true")
    complete_environment = environment.dup
    if complete_environment["RAILS_ENV"] == "production" &&
        complete_environment["AFTER_FOUR_DATABASE_MODE"] != "provisioning"
      {
        "ACTIVE_RECORD_ENCRYPTION_PRIMARY_KEY" => "proof-primary-key",
        "ACTIVE_RECORD_ENCRYPTION_DETERMINISTIC_KEY" => "proof-deterministic-key",
        "ACTIVE_RECORD_ENCRYPTION_KEY_DERIVATION_SALT" => "proof-key-derivation-salt"
      }.each do |name, value|
        complete_environment[name] = value unless complete_environment.key?(name) ||
          complete_environment.key?("#{name}_FILE")
      end
    end

    Open3.capture3(complete_environment, "sh", entrypoint.to_s, "sh", "-c", command)
  end
end
