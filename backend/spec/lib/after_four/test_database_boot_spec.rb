require "spec_helper"
require "open3"

RSpec.describe "test database boot safety" do
  it "refuses direct Rails test boot before Rails is loaded" do
    environment = ENV.to_h.transform_values { nil }
    environment["PATH"] = ENV.fetch("PATH")
    environment["HOME"] = ENV.fetch("HOME")
    environment["RAILS_ENV"] = "test"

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
    environment = ENV.to_h.transform_values { nil }
    environment["PATH"] = ENV.fetch("PATH")
    environment["HOME"] = ENV.fetch("HOME")
    environment["RAILS_ENV"] = "development"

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
end
