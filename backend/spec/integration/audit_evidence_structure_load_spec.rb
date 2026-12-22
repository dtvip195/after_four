require "rails_helper"
require Rails.root.join("spec/support/disposable_migration_database")

RSpec.describe "Audit Evidence structure-load contract" do
  it "restores the immutable Brand producer registration and Branch evidence function ACL" do
    DisposableMigrationDatabase.open do |database|
      database.load_structure!
      database.migrate!

      expect(database.query_value(<<~SQL)).to eq("workforce.employee.created")
        SELECT event_type
        FROM brand_audit_event_catalog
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
          FROM brand_audit_event_catalog
         WHERE registration_id IN (
           'c5000000-0000-4000-8000-000000000201'::uuid,
           'c5000000-0000-4000-8000-000000000202'::uuid,
           'c5000000-0000-4000-8000-000000000203'::uuid,
           'c5000000-0000-4000-8000-000000000204'::uuid
         )
      SQL
      expect(database.query_value(<<~SQL)).to eq("2")
        SELECT count(*)
          FROM pg_constraint
         WHERE conrelid = 'public.employee_branch_assignments'::regclass
           AND conname IN (
             'employee_branch_assignments_no_overlapping_primary',
             'employee_branch_assignments_no_overlapping_employee_branch'
           )
      SQL
      expect(database.migration_versions).to eq(DisposableMigrationDatabase::ALL_MIGRATION_VERSIONS)
    end
  end
end
