require "rails_helper"
require Rails.root.join("spec/support/disposable_migration_database")

RSpec.describe "B2 employee branch assignment persistence", :b2_database do
  around do |example|
    DisposableMigrationDatabase.open do |database|
      database.migrate!
      @database = database
      example.run
    end
  end

  def uuid(number)
    format("00000000-0000-0000-0000-%012d", number)
  end

  def insert_scope_fixture
    now = Time.utc(2026, 11, 28)
    @database.with_sql_connection do |connection|
      connection.exec("BEGIN")
      connection.exec_params(
        "INSERT INTO brands (id, organization_id, name, slug, lock_version, created_at, updated_at) " \
        "VALUES ($1, $2, 'B2 Brand', 'b2-brand', 0, $3, $3)",
        [ uuid(2), uuid(1), now ]
      )
      connection.exec_params(
        "INSERT INTO organizations (id, brand_id, name, lock_version, created_at, updated_at) " \
        "VALUES ($1, $2, 'B2 Org', 0, $3, $3)",
        [ uuid(1), uuid(2), now ]
      )
      connection.exec_params(
        "INSERT INTO branches (id, brand_id, organization_id, name, timezone_name, lock_version, " \
        "created_at, updated_at) VALUES ($1, $2, $3, 'B2 Branch', 'UTC', 0, $4, $4)",
        [ uuid(3), uuid(2), uuid(1), now ]
      )
      connection.exec("COMMIT")
    rescue StandardError
      connection.exec("ROLLBACK")
      raise
    end
    @database.execute(
      "INSERT INTO employees (id, organization_id, lock_version, created_at, updated_at) VALUES ($1, $2, 0, $3, $3)",
      [ uuid(4), uuid(1), now ]
    )
  end

  def insert_assignment(overrides = {})
    values = {
      id: uuid(10), organization_id: uuid(1), brand_id: uuid(2), employee_id: uuid(4),
      branch_id: uuid(3), kind: "primary", from: Time.utc(2026, 11, 28), until: nil,
      reason: "Owner-approved test fixture", owner: uuid(5), actor: uuid(6)
    }.merge(overrides)
    @database.execute(<<~SQL, values.values_at(:id, :organization_id, :brand_id, :employee_id, :branch_id, :kind, :from, :until, :reason, :owner, :actor))
      INSERT INTO employee_branch_assignments
        (id, organization_id, brand_id, employee_id, branch_id, assignment_kind,
         effective_from, effective_until, reason, owner_approval_reference,
         approved_by_actor_reference, supersession_generation, lock_version, created_at, updated_at)
      VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11,0,0,$7,$7)
    SQL
  end

  it "accepts an attributable valid fixture without proving approval or actor authority" do
    insert_scope_fixture
    insert_assignment

    expect(@database.query_value("SELECT count(*) FROM employee_branch_assignments")).to eq("1")
  end

  it "rejects D4 scope mismatches through native composite foreign keys" do
    insert_scope_fixture

    expect { insert_assignment(employee_id: uuid(99)) }.to raise_error(PG::ForeignKeyViolation)
    expect { insert_assignment(brand_id: uuid(99)) }.to raise_error(PG::ForeignKeyViolation)
    expect { insert_assignment(branch_id: uuid(99)) }.to raise_error(PG::ForeignKeyViolation)
    expect(@database.query_value("SELECT count(*) FROM employee_branch_assignments")).to eq("0")
  end

  it "rejects null, malformed, zero, and replayed approval references" do
    insert_scope_fixture

    expect { insert_assignment(owner: nil) }.to raise_error(PG::NotNullViolation)
    expect { insert_assignment(actor: "not-a-uuid") }.to raise_error(PG::InvalidTextRepresentation)
    expect { insert_assignment(owner: "00000000-0000-0000-0000-000000000000") }
      .to raise_error(PG::CheckViolation)

    first_from = Time.utc(2026, 11, 28)
    insert_assignment(kind: "temporary", from: first_from, until: first_from + 1.hour)
    expect { insert_assignment(id: uuid(11), from: first_from + 1.hour) }
      .to raise_error(PG::UniqueViolation)
    expect(@database.query_value("SELECT count(*) FROM employee_branch_assignments")).to eq("1")
  end

  it "rejects direct provenance rewrites and deletes" do
    insert_scope_fixture
    insert_assignment

    expect do
      @database.execute(
        "UPDATE employee_branch_assignments SET owner_approval_reference = $1, lock_version = 1, updated_at = updated_at + interval '1 second' WHERE id = $2",
        [ uuid(20), uuid(10) ]
      )
    end.to raise_error(PG::Error) { |error| expect(error.result.error_field(PG::Result::PG_DIAG_SQLSTATE)).to eq("P2A04") }
    expect { @database.execute("DELETE FROM employee_branch_assignments WHERE id = $1", [ uuid(10) ]) }
      .to raise_error(PG::Error)
  end

  it "maps exact D6 types and rejects malformed persisted values without repair" do
    record_class = Struct.new(*%i[
      id organization_id brand_id employee_id branch_id assignment_kind effective_from effective_until
      terminated_at reason owner_approval_reference approved_by_actor_reference
      termination_approval_reference ended_by_actor_reference supersession_generation
      superseded_by_assignment_id superseded_at lock_version created_at updated_at
    ], keyword_init: true)
    now = Time.utc(2026, 11, 28)
    record = record_class.new(
      id: uuid(10), organization_id: uuid(1), brand_id: uuid(2), employee_id: uuid(4), branch_id: uuid(3),
      assignment_kind: "primary", effective_from: now, effective_until: nil, terminated_at: nil,
      reason: "Attributable", owner_approval_reference: uuid(5), approved_by_actor_reference: uuid(6),
      termination_approval_reference: nil, ended_by_actor_reference: nil, supersession_generation: 0,
      superseded_by_assignment_id: nil, superseded_at: nil, lock_version: 0, created_at: now, updated_at: now
    )
    mapper = Workforce::Infrastructure::Persistence::EmployeeBranchAssignmentMapper.new
    assignment = mapper.to_domain(record)

    expect(assignment.owner_approval_reference)
      .to be_a(Workforce::Domain::ValueObjects::OwnerApprovalReference)
    expect(assignment.approved_by_actor_reference)
      .to be_a(Workforce::Domain::ValueObjects::ApprovingActorReference)
    record.owner_approval_reference = "not-a-uuid"
    expect { mapper.to_domain(record) }
      .to raise_error(Workforce::Infrastructure::Persistence::EmployeeBranchAssignmentMapper::InvalidPersistedState)
  end
end
