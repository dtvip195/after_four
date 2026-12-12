require "spec_helper"
require "open3"
require "erb"

RSpec.describe "test database boot safety" do
  BUNDLER_RUNTIME_KEYS = %w[BUNDLE_APP_CONFIG BUNDLE_PATH GEM_HOME].freeze

  it "refuses direct Rails test boot before Rails is loaded" do
    environment = isolated_environment(rails_env: "test")

    _stdout, stderr, status = Open3.capture3(
      environment,
      "bundle", "exec", "ruby", "-e",
      'at_exit { warn "rails_loaded=#{defined?(Rails) ? "yes" : "no"}" }; require "./config/boot"',
      chdir: File.expand_path("../../..", __dir__)
    )

    expect(status.exitstatus).to eq(78)
    expect(stderr).to include("test database execution mode is required")
    expect(stderr).to include("rails_loaded=no")
  end

  it "refuses db:test:prepare without authorization before Rails is loaded" do
    environment = isolated_environment(rails_env: "development")

    _stdout, stderr, status = Open3.capture3(
      environment,
      "bundle", "exec", "ruby", "-e",
      'ARGV.replace(["db:test:prepare"]); at_exit { warn "rails_loaded=#{defined?(Rails) ? "yes" : "no"}" }; require "./config/boot"',
      chdir: File.expand_path("../../..", __dir__)
    )

    expect(status.exitstatus).to eq(78)
    expect(stderr).to include("RAILS_ENV must be test")
    expect(stderr).to include("rails_loaded=no")
  end

  it "allows the inactive test stanza to render without a test database target" do
    original = ENV.delete("POSTGRES_TEST_DATABASE")
    source = File.read(File.expand_path("../../../config/database.yml", __dir__))

    expect { ERB.new(source).result }.not_to raise_error
  ensure
    ENV["POSTGRES_TEST_DATABASE"] = original if original
  end

  def isolated_environment(rails_env:)
    ENV.to_h.transform_values { nil }.merge(
      "PATH" => ENV.fetch("PATH"),
      "HOME" => ENV.fetch("HOME"),
      "RAILS_ENV" => rails_env,
      **BUNDLER_RUNTIME_KEYS.to_h { |key| [ key, ENV[key] ] }.compact
    )
  end
end
