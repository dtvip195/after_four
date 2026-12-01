require "spec_helper"
require "open3"
require "pathname"
require "tmpdir"

RSpec.describe "production container entrypoint" do
  let(:entrypoint) { Pathname.new(__dir__).join("../../bin/container-entrypoint").expand_path }

  it "loads database and Rails secrets from separate files without printing them" do
    Dir.mktmpdir("after-four-entrypoint") do |directory|
      database_url = "postgresql://runtime:proof@database/after_four"
      secret_key_base = "proof-secret-key-base"
      database_file = write_secret(directory, "database_url", database_url)
      key_file = write_secret(directory, "secret_key_base", secret_key_base)
      environment = {
        "RAILS_ENV" => "production",
        "DATABASE_URL_FILE" => database_file,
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
        '[ "$DATABASE_URL" = "$EXPECTED_DATABASE_URL" ] && ' \
          '[ "$SECRET_KEY_BASE" = "$EXPECTED_SECRET_KEY_BASE" ]'
      )

      expect(status).to be_success
      expect(output).to be_empty
      expect(error).to be_empty
    end
  end

  it "rejects ambiguous, empty, and multiline secret inputs" do
    Dir.mktmpdir("after-four-entrypoint") do |directory|
      valid_key = write_secret(directory, "key", "proof-key")
      empty_database = write_secret(directory, "empty", "")
      multiline_database = write_secret(directory, "multiline", "first\nsecond\n")

      ambiguous = run_entrypoint(
        "RAILS_ENV" => "production",
        "DATABASE_URL" => "postgresql://inline",
        "DATABASE_URL_FILE" => multiline_database,
        "SECRET_KEY_BASE_FILE" => valid_key
      )
      empty = run_entrypoint(
        "RAILS_ENV" => "production",
        "DATABASE_URL_FILE" => empty_database,
        "SECRET_KEY_BASE_FILE" => valid_key
      )
      multiline = run_entrypoint(
        "RAILS_ENV" => "production",
        "DATABASE_URL_FILE" => multiline_database,
        "SECRET_KEY_BASE_FILE" => valid_key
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

  def run_entrypoint(environment)
    Open3.capture3(environment, "sh", entrypoint.to_s, "true")
  end
end
