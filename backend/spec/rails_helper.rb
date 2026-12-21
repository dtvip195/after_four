require "spec_helper"

ENV["RAILS_ENV"] ||= "test"
require_relative "../config/environment"

abort("The Rails environment is running in production mode!") if Rails.env.production?

require "rspec/rails"
require "shoulda/matchers"
require_relative "support/audit_event_cleanup"
require_relative "support/concurrent_request_test_support"
require_relative "support/ordering_application_test_support"
require_relative "support/permission_profile_authority_test_support"
require_relative "support/api_authorization_query_evidence"
require_relative "support/session_cookie_test_support"

begin
  ActiveRecord::Migration.maintain_test_schema!
rescue ActiveRecord::PendingMigrationError => e
  abort e.to_s.strip
end

Shoulda::Matchers.configure do |config|
  config.integrate do |with|
    with.test_framework :rspec
    with.library :rails
  end
end

RSpec.configure do |config|
  config.use_transactional_fixtures = true
  config.filter_run_excluding b2_database: true unless ENV["B2_DATABASE_PROOF_AUTHORIZED"] == "1"
  config.include FactoryBot::Syntax::Methods
  config.include AuditEventCleanup
  config.include ConcurrentRequestTestSupport
  config.include OrderingApplicationTestSupport
  config.include PermissionProfileAuthorityTestSupport
  config.include SessionCookieTestSupport
  config.before do
    Api::V1::Auth::SessionsController::SECURITY_RATE_LIMIT_STORE.clear_for_test!
    Api::V1::OwnerAuthenticationController::SECURITY_RATE_LIMIT_STORE.clear_for_test!
    Api::V1::PlatformRootAuthenticationController::SECURITY_RATE_LIMIT_STORE.clear_for_test!
  end
  config.around do |example|
    runtime_scope_keys = []
    subscriber = ActiveSupport::Notifications.subscribe("after_four.api_authorization.query_scope") do |_name, _started, _finished, _unique_id, payload|
      runtime_scope_keys << "#{payload.fetch(:controller_path)}##{payload.fetch(:action)}"
    end
    example.run
  ensure
    ActiveSupport::Notifications.unsubscribe(subscriber) if subscriber
    ApiAuthorizationQueryEvidence.observe(example, runtime_scope_keys: runtime_scope_keys || [])
  end
  config.after(:suite) do
    ApiAuthorizationQueryEvidence.verify! if ENV["VERIFY_API_AUTHORIZATION_QUERY_EVIDENCE"] == "1"
  end
  config.filter_rails_from_backtrace!
end
