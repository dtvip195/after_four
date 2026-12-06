require "json"
require "rails_helper"
require_relative "../support/disposable_migration_database"

RSpec.describe "Platform Administration governance concurrency" do
  it "fails closed for duplicate evidence and overlapping final-Owner departures" do
    DisposableMigrationDatabase.open do |database|
      database.migrate!
      result = database.run_rails_runner!(
        Rails.root.join("script/verify_owner_governance_concurrency.rb")
      )
      evidence_line = result.stdout.lines.find do |line|
        line.start_with?("GOVERNANCE_CONCURRENCY_EVIDENCE=")
      end
      evidence = JSON.parse(evidence_line.to_s.split("=", 2).last)

      expect(evidence).to include(
        "same_target_proposals" => 1,
        "duplicate_decisions" => 1,
        "overlapping_departure_proposals" => %w[executed superseded],
        "overlapping_departure_memberships" => %w[active departed]
      )
    end
  end
end
