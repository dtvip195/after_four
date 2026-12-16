require "rails_helper"
require Rails.root.join("spec/support/disposable_migration_database")

RSpec.describe "Full migration replay" do
  self.use_transactional_tests = false

  it "rebuilds the current Brand-rooted schema from an empty database" do
    DisposableMigrationDatabase.open do |database|
      database.migrate!

      expect(database.migration_versions)
        .to eq(DisposableMigrationDatabase::ALL_MIGRATION_VERSIONS)
      expect(database.query_value("SELECT to_regclass('public.brand_audit_event_catalog')"))
        .to eq("brand_audit_event_catalog")
      expect(database.query_value("SELECT to_regclass('public.organization_audit_event_catalog')"))
        .to be_nil
      expect(database.query_value("SELECT to_regclass('public.owner_governance_policies')"))
        .to eq("owner_governance_policies")
      expect(database.query_value("SELECT to_regclass('public.owner_assignment_proposals')"))
        .to eq("owner_assignment_proposals")
      expect(database.query_value("SELECT to_regclass('public.owner_assignment_decisions')"))
        .to eq("owner_assignment_decisions")
      expect(database.query_value("SELECT to_regclass('public.owner_invitations')"))
        .to eq("owner_invitations")
    end
  end
end
