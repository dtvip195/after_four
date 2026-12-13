require "rails_helper"
require Rails.root.join("spec/support/disposable_migration_database")

RSpec.describe "POS-2A B2 schema contract", :b2_database do
  around do |example|
    DisposableMigrationDatabase.open do |database|
      database.migrate!
      @database = database
      example.run
    end
  end

  it "contains the exact B2 object inventory" do
    expect(@database.b2_objects).to eq(DisposableMigrationDatabase::EXPECTED_B2_OBJECTS_AT_HEAD)
  end

  it "runs only on the exact approved PostgreSQL 18.7 server" do
    expect(@database.query_value("SHOW server_version_num")).to eq("180007")
  end

  it "uses exact extension version, schema, owner and UUID GiST operator class" do
    extension = @database.query_rows(<<~SQL)
      SELECT e.extname, e.extversion, n.nspname, r.rolname
      FROM pg_extension e
      JOIN pg_namespace n ON n.oid = e.extnamespace
      JOIN pg_roles r ON r.oid = e.extowner
      WHERE e.extname = 'btree_gist'
    SQL
    expect(extension.length).to eq(1)
    expect(extension.first[0, 3]).to eq(%w[btree_gist 1.8 public])
    expect(extension.first.fetch(3)).not_to be_empty
    expect(@database.query_value(<<~SQL).to_i).to be >= 1
      SELECT count(*)
      FROM pg_opclass opc
      JOIN pg_am am ON am.oid = opc.opcmethod
      WHERE am.amname = 'gist' AND opc.opcintype = 'uuid'::regtype
    SQL
  end

  it "has exact D4 composite foreign keys and restrictive actions" do
    definitions = @database.query_rows(<<~SQL).to_h
      SELECT conname, pg_get_constraintdef(oid, true)
      FROM pg_constraint
      WHERE conrelid = 'employee_branch_assignments'::regclass
        AND conname LIKE 'fk_employee_branch_assignments_%'
      ORDER BY conname
    SQL
    expect(definitions.fetch("fk_employee_branch_assignments_employee_organization"))
      .to include("FOREIGN KEY (employee_id, organization_id)")
    expect(definitions.fetch("fk_employee_branch_assignments_branch_brand"))
      .to include("FOREIGN KEY (branch_id, brand_id)")
    expect(definitions.fetch("fk_employee_branch_assignments_canonical_organization_brand"))
      .to include("FOREIGN KEY (organization_id, brand_id)")
    expect(definitions.values).to all(include("ON DELETE RESTRICT"))
    expect(definitions.values).to all(
      satisfy { |definition| definition.exclude?("CASCADE") && definition.exclude?("SET NULL") }
    )
  end

  it "has exact trigger security, search path and enabled state" do
    rows = @database.query_rows(<<~SQL)
      SELECT p.proname, p.prosecdef::text, array_to_string(p.proconfig, ','), t.tgname, t.tgenabled
      FROM pg_proc p
      JOIN pg_trigger t ON t.tgfoid = p.oid
      WHERE p.proname LIKE 'workforce_%'
      ORDER BY p.proname
    SQL
    expect(rows.map(&:first)).to contain_exactly(
      "workforce_protect_employee_branch_assignment",
      "workforce_reject_history_truncate",
      "workforce_reject_history_truncate",
      "workforce_validate_assignment_supersession"
    )
    expect(rows.map { |row| row.fetch(3) }).to include(
      "employee_branch_assignments_reject_truncate",
      "employees_reject_truncate"
    )
    expect(rows).to all(satisfy { |row| row[1] == "false" && row[2].include?("search_path=pg_catalog, public") && row[4] == "O" })
  end

  it "preserves the v6 INSERT/UPDATE/DELETE trigger and ordered lineage guards" do
    trigger = @database.query_value(<<~SQL)
      SELECT pg_get_triggerdef(oid, true)
      FROM pg_trigger
      WHERE tgname = 'employee_branch_assignments_protect_history'
    SQL
    expect(trigger).to include("BEFORE INSERT OR DELETE OR UPDATE")

    protection = @database.query_value(<<~SQL)
      SELECT pg_get_functiondef('workforce_protect_employee_branch_assignment()'::regprocedure)
    SQL
    expect(protection).to include("NEW.updated_at <= OLD.updated_at")
    expect(protection).to include("predecessor_generation = 2147483647")
    expect(protection).to include("predecessor_generation + 1")

    validator = @database.query_value(<<~SQL)
      SELECT pg_get_functiondef('workforce_validate_assignment_supersession()'::regprocedure)
    SQL
    expect(validator.index("predecessor_generation = 2147483647"))
      .to be < validator.index("predecessor_generation + 1")
    expect(validator.index("predecessor_generation + 1"))
      .to be < validator.index("non-root employee branch assignment has no predecessor")
  end
end
