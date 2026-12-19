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
      policy_rows = database.execute(<<~SQL).to_a
        SELECT version, status
        FROM public.owner_governance_policies
        ORDER BY effective_from, version
      SQL
      expect(policy_rows).to eq(
        [
          { "version" => "provisional-v1", "status" => "retired" },
          { "version" => "qualified-majority-v2", "status" => "approved" }
        ]
      )
    end
  end

  it "loads the exact governance policy history from structure.sql into a fresh database" do
    DisposableMigrationDatabase.open do |database|
      database.load_structure!

      policy_rows = database.execute(<<~SQL).to_a
        SELECT version, status
        FROM public.owner_governance_policies
        ORDER BY effective_from, version
      SQL
      expect(policy_rows).to eq(
        [
          { "version" => "provisional-v1", "status" => "retired" },
          { "version" => "qualified-majority-v2", "status" => "approved" }
        ]
      )
      expect(database.query_value("SELECT count(*) FROM owner_governance_policies")).to eq("2")
    end
  end

  it "does not duplicate governance policy history when preparation is repeated" do
    DisposableMigrationDatabase.open do |database|
      database.migrate!
      database.migrate!

      expect(database.query_value("SELECT count(*) FROM owner_governance_policies")).to eq("2")
      expect(database.query_value("SELECT count(DISTINCT version) FROM owner_governance_policies")).to eq("2")
      expect(database.query_value("SELECT count(*) FROM owner_governance_policies WHERE status = 'approved'")).to eq("1")
    end
  end
end
