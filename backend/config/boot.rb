ENV["BUNDLE_GEMFILE"] ||= File.expand_path("../Gemfile", __dir__)

require "bundler/setup" # Set up gems listed in the Gemfile.

require_relative "../lib/after_four/test_database_safety"

begin
  AfterFour::TestDatabaseSafety.verify_boot!
rescue AfterFour::TestDatabaseSafety::UnsafeConfigurationError => error
  warn "Test database safety refusal: #{error.message}"
  exit 78
end

require "bootsnap/setup" # Speed up boot time by caching expensive operations.
