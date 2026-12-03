require "rails_helper"
require Rails.root.join("spec/support/disposable_migration_database")

RSpec.describe "POS-2A B2 migration lifecycle", :b2_database do
  SUCCESSOR_MIGRATION_VERSIONS = %w[20261201100000 20261201090000].freeze
  # Exercise B2 rollback before the later POS 2C foreign keys deliberately make
  # the candidate ancestry indexes non-removable.
  PRE_POS_2C_MIGRATION_VERSION = "20261202121000"

  around do |example|
    DisposableMigrationDatabase.open do |database|
      @database = database
      example.run
    end
  end

  it "migrates the exact versions and rolls an empty relation down in reverse order" do
    @database.migrate!(target: PRE_POS_2C_MIGRATION_VERSION)
    expect(@database.migration_versions).to include(
      DisposableMigrationDatabase::B2_EXTENSION_MIGRATION_VERSION,
      DisposableMigrationDatabase::B2_ASSIGNMENT_MIGRATION_VERSION
    )
    expect(@database.b2_objects).to eq(DisposableMigrationDatabase::EXPECTED_B2_OBJECTS)

    SUCCESSOR_MIGRATION_VERSIONS.each { |version| @database.migrate_down!(version: version) }
    @database.migrate_down!(version: DisposableMigrationDatabase::B2_ASSIGNMENT_MIGRATION_VERSION)
    @database.migrate_down!(version: DisposableMigrationDatabase::B2_EXTENSION_MIGRATION_VERSION)
    expect(@database.b2_absent?).to be(true)

    @database.migrate_up!(version: DisposableMigrationDatabase::B2_EXTENSION_MIGRATION_VERSION)
    @database.migrate_up!(version: DisposableMigrationDatabase::B2_ASSIGNMENT_MIGRATION_VERSION)
    SUCCESSOR_MIGRATION_VERSIONS.reverse_each { |version| @database.migrate_up!(version: version) }
    expect(@database.b2_objects).to eq(DisposableMigrationDatabase::EXPECTED_B2_OBJECTS)
  end

  it "refuses relation rollback when a test fixture exists" do
    @database.migrate!(target: PRE_POS_2C_MIGRATION_VERSION)
    fixture = @database.insert_reference_fixture
    employee_id = SecureRandom.uuid
    now = Time.utc(2026, 11, 28)
    @database.execute(
      "INSERT INTO employees (id, organization_id, lock_version, created_at, updated_at) VALUES ($1,$2,0,$3,$3)",
      [ employee_id, fixture.fetch(:organization_id), now ]
    )
    @database.execute(<<~SQL, [ SecureRandom.uuid, fixture.fetch(:organization_id), fixture.fetch(:brand_id), employee_id, fixture.fetch(:branch_id), now, SecureRandom.uuid, SecureRandom.uuid ])
      INSERT INTO employee_branch_assignments
        (id, organization_id, brand_id, employee_id, branch_id, assignment_kind,
         effective_from, reason, owner_approval_reference, approved_by_actor_reference,
         supersession_generation, lock_version, created_at, updated_at)
      VALUES ($1,$2,$3,$4,$5,'primary',$6,'Rollback refusal',$7,$8,0,0,$6,$6)
    SQL

    SUCCESSOR_MIGRATION_VERSIONS.each { |version| @database.migrate_down!(version: version) }
    result = @database.migrate_down!(
      version: DisposableMigrationDatabase::B2_ASSIGNMENT_MIGRATION_VERSION,
      allow_failure: true
    )
    expect(result).not_to be_success
    expect(@database.query_value("SELECT count(*) FROM employee_branch_assignments")).to eq("1")
  end

  it "fails closed if btree_gist already exists" do
    @database.migrate!(target: "20261126120000")
    @database.execute("CREATE EXTENSION btree_gist WITH SCHEMA public VERSION '1.8'")

    result = @database.migrate_up!(
      version: DisposableMigrationDatabase::B2_EXTENSION_MIGRATION_VERSION,
      allow_failure: true
    )
    expect(result).not_to be_success
    expect(@database.query_value("SELECT to_regclass('public.employee_branch_assignments') IS NULL")).to eq("t")
  end
end
