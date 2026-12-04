require "rails_helper"
require Rails.root.join("spec/support/disposable_migration_database")

RSpec.describe "Audit Evidence structure-load contract" do
  it "restores the immutable producer registration and legacy function ACL" do
    DisposableMigrationDatabase.open do |database|
      database.load_structure!

      expect(database.query_value(<<~SQL)).to eq("workforce.employee.created")
        SELECT event_type
        FROM organization_audit_event_catalog
        WHERE registration_id = 'a4000000-0000-4000-8000-000000000001'::uuid
      SQL
      expect(database.query_value(<<~SQL)).to eq("false")
        SELECT has_function_privilege(
          'public',
          'public.prevent_audit_event_mutation()'::regprocedure,
          'EXECUTE'
        )::text
      SQL
      expect(database.query_value(<<~SQL)).to eq("4")
        SELECT count(*)
          FROM organization_audit_event_catalog
         WHERE registration_id IN (
           'c5000000-0000-4000-8000-000000000201'::uuid,
           'c5000000-0000-4000-8000-000000000202'::uuid,
           'c5000000-0000-4000-8000-000000000203'::uuid,
           'c5000000-0000-4000-8000-000000000204'::uuid
         )
      SQL
      expect(database.migration_versions).to eq(DisposableMigrationDatabase::ALL_MIGRATION_VERSIONS)
    end
  end
end
