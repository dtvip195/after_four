require "rails_helper"
require Rails.root.join("spec/support/disposable_migration_database")

RSpec.describe "B2 employee branch assignment concurrency", :b2_database do
  self.use_transactional_tests = false

  around do |example|
    DisposableMigrationDatabase.open do |database|
      database.migrate!
      @database = database
      seed_scope
      example.run
    end
  end

  def uuid(number)
    format("00000000-0000-0000-0000-%012d", number)
  end

  def seed_scope
    now = Time.utc(2026, 11, 28)
    @database.with_sql_connection do |connection|
      connection.exec("BEGIN")
      connection.exec_params(<<~SQL, [ uuid(3), uuid(1), uuid(4), uuid(2), now ])
        INSERT INTO brands (id, organization_id, name, slug, lock_version, created_at, updated_at)
        VALUES ($1, $2, 'B2 Brand A', 'b2-brand-a', 0, $5, $5),
               ($3, $4, 'B2 Brand B', 'b2-brand-b', 0, $5, $5)
      SQL
      connection.exec_params(<<~SQL, [ uuid(1), uuid(3), uuid(2), uuid(4), now ])
        INSERT INTO organizations (id, brand_id, name, lock_version, created_at, updated_at)
        VALUES ($1, $2, 'B2 Org A', 0, $5, $5), ($3, $4, 'B2 Org B', 0, $5, $5)
      SQL
      connection.exec_params(<<~SQL, [ uuid(5), uuid(3), uuid(1), uuid(6), uuid(4), uuid(2), now ])
        INSERT INTO branches
          (id, brand_id, organization_id, name, timezone_name, lock_version, created_at, updated_at)
        VALUES ($1, $2, $3, 'B2 Branch A', 'UTC', 0, $7, $7),
               ($4, $5, $6, 'B2 Branch B', 'UTC', 0, $7, $7)
      SQL
      connection.exec("COMMIT")
    rescue StandardError
      connection.exec("ROLLBACK")
      raise
    end
    @database.execute(<<~SQL, [ uuid(7), uuid(1), now ])
      INSERT INTO employees (id, organization_id, lock_version, created_at, updated_at)
      VALUES ($1, $2, 0, $3, $3)
    SQL
  end

  def assignment_sql(id: uuid(10), branch_id: uuid(5), effective_from: "2026-11-28 00:00:00+00")
    <<~SQL
      INSERT INTO employee_branch_assignments
        (id, organization_id, brand_id, employee_id, branch_id, assignment_kind,
         effective_from, reason, owner_approval_reference, approved_by_actor_reference,
         supersession_generation, lock_version, created_at, updated_at)
      VALUES ('#{id}', '#{uuid(1)}', '#{uuid(3)}', '#{uuid(7)}', '#{branch_id}', 'primary',
              '#{effective_from}', 'Concurrency proof fixture', '#{id}', '#{uuid(9)}',
              0, 0, '2026-11-28 00:00:00+00', '2026-11-28 00:00:00+00')
    SQL
  end

  def sqlstate(error)
    error.result.error_field(PG::Result::PG_DIAG_SQLSTATE)
  end

  def assert_insert_then_reparent_is_serialized(reparent_sql)
    @database.with_sql_connection do |inserter|
      @database.with_sql_connection do |reparenter|
        inserter.exec("BEGIN")
        inserter.exec(assignment_sql)
        reparenter.exec("BEGIN")
        reparenter.exec("SET LOCAL lock_timeout = '250ms'")

        expect { reparenter.exec(reparent_sql) }
          .to raise_error(PG::Error) { |error| expect(sqlstate(error)).to eq("55P03") }
        reparenter.exec("ROLLBACK")
        inserter.exec("COMMIT")
      ensure
        inserter.exec("ROLLBACK") unless inserter.transaction_status == PG::PQTRANS_IDLE
        reparenter.exec("ROLLBACK") unless reparenter.transaction_status == PG::PQTRANS_IDLE
      end
    end
  end

  def assert_reparent_then_insert_rejects_stale_scope(reparent_sql)
    @database.with_sql_connection do |reparenter|
      @database.with_sql_connection do |inserter|
        reparenter.exec("BEGIN")
        reparenter.exec(reparent_sql)
        inserter.exec("BEGIN")
        inserter.exec("SET LOCAL lock_timeout = '2s'")

        outcome = Queue.new
        thread = Thread.new do
          inserter.exec(assignment_sql)
          inserter.exec("COMMIT")
          outcome << :committed
        rescue PG::Error => error
          outcome << error
        end
        sleep 0.05
        reparenter.exec("COMMIT")
        thread.join(3) || raise("stale-scope insert did not resolve")

        result = outcome.pop
        expect(result).to be_a(PG::ForeignKeyViolation)
        expect(sqlstate(result)).to eq("23503")
        inserter.exec("ROLLBACK") unless inserter.transaction_status == PG::PQTRANS_IDLE
      ensure
        reparenter.exec("ROLLBACK") unless reparenter.transaction_status == PG::PQTRANS_IDLE
        inserter.exec("ROLLBACK") unless inserter.transaction_status == PG::PQTRANS_IDLE
      end
    end
  end

  fixture_uuid = ->(number) { format("00000000-0000-0000-0000-%012d", number) }
  employee_reparent_sql =
    "UPDATE employees SET organization_id = '#{fixture_uuid.call(2)}' " \
    "WHERE id = '#{fixture_uuid.call(7)}'"
  branch_reparent_sql =
    "UPDATE branches SET brand_id = '#{fixture_uuid.call(4)}' WHERE id = '#{fixture_uuid.call(5)}'"
  brand_reparent_sql =
    "UPDATE brands SET organization_id = '#{fixture_uuid.call(2)}' WHERE id = '#{fixture_uuid.call(3)}'"

  it "blocks Employee to Organization reparenting when the assignment insert wins the key lock" do
    assert_insert_then_reparent_is_serialized(employee_reparent_sql)
  end

  it "rejects a stale assignment when Employee to Organization reparenting commits first" do
    assert_reparent_then_insert_rejects_stale_scope(employee_reparent_sql)
  end

  it "blocks Branch to Brand reparenting when the assignment insert wins the key lock" do
    assert_insert_then_reparent_is_serialized(branch_reparent_sql)
  end

  it "rejects Branch to Brand reparenting against the canonical Organization anchor" do
    expect { @database.execute(branch_reparent_sql) }
      .to raise_error(PG::ForeignKeyViolation) { |error| expect(sqlstate(error)).to eq("23503") }
  end

  it "rejects Brand to Organization reparenting at the deferred canonical anchor" do
    @database.with_sql_connection do |connection|
      connection.exec("BEGIN")
      connection.exec(brand_reparent_sql)
      expect { connection.exec("COMMIT") }
        .to raise_error(PG::CheckViolation) { |error| expect(sqlstate(error)).to eq("23514") }
    ensure
      connection.exec("ROLLBACK") unless connection.transaction_status == PG::PQTRANS_IDLE
    end
  end

  it "allows only one of two overlapping primary assignments to commit" do
    @database.with_sql_connection do |first|
      @database.with_sql_connection do |second|
        first.exec("BEGIN")
        second.exec("BEGIN")
        first.exec(assignment_sql(id: uuid(10)))
        second.exec(assignment_sql(id: uuid(11)))
        first.exec("COMMIT")

        expect { second.exec("COMMIT") }
          .to raise_error(PG::ExclusionViolation) { |error| expect(sqlstate(error)).to eq("23P01") }
      ensure
        first.exec("ROLLBACK") unless first.transaction_status == PG::PQTRANS_IDLE
        second.exec("ROLLBACK") unless second.transaction_status == PG::PQTRANS_IDLE
      end
    end
  end

  it "does not let an in-transaction reader report pending lineage as effective" do
    @database.with_active_record_connection do
      ActiveRecord::Base.transaction do
        ActiveRecord::Base.connection.execute(assignment_sql)
        reader = Workforce::Infrastructure::Persistence::ActiveRecordEmployeeBranchAssignmentReader.new

        expect do
          reader.read_complete_lineage(
            organization_reference: Workforce::Domain::ValueObjects::OrganizationReference.new(uuid(1)),
            employee_id: Workforce::Domain::ValueObjects::EmployeeId.new(uuid(7)),
            branch_reference: Workforce::Domain::ValueObjects::BranchReference.new(uuid(5))
          )
        end.to raise_error(Workforce::Application::Ports::EmployeeBranchAssignmentReader::IncompleteRead)
        raise ActiveRecord::Rollback
      end
    end
  end
end
