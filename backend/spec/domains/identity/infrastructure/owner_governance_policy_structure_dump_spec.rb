require "rails_helper"
require Rails.root.join("spec/support/disposable_migration_database")

RSpec.describe "Owner governance policy structure dump" do
  self.use_transactional_tests = false

  def expect_invalid_history(rows, message)
    connection = instance_double(ActiveRecord::ConnectionAdapters::AbstractAdapter, select_all: rows)

    expect do
      Identity::Infrastructure::Persistence::OwnerGovernancePolicyStructureDump.dump(connection:)
    end.to raise_error do |error|
      expect(error.class.name).to eq(
        "Identity::Infrastructure::Persistence::OwnerGovernancePolicyStructureDump::InvalidPolicyHistory"
      )
      expect(error.message).to eq(message)
    end
  end

  def policy_row(version:, status:, effective_from:, retired_at:)
    {
      "version" => version,
      "status" => status,
      "addition_rule" => "platform_root_only",
      "removal_rule" => "qualified_majority",
      "root_countersign_removal" => true,
      "protect_final_active_owner" => true,
      "rules" => {},
      "effective_from" => effective_from,
      "retired_at" => retired_at
    }
  end

  def valid_policy_rows
    transition = Time.utc(2026, 12, 16, 3, 20, 27, 958_903)
    [
      policy_row(
        version: "provisional-v1",
        status: "retired",
        effective_from: Time.utc(2026, 12, 16, 3, 20, 27, 763_938),
        retired_at: transition
      ),
      policy_row(
        version: "qualified-majority-v2",
        status: "approved",
        effective_from: transition,
        retired_at: nil
      )
    ]
  end

  it "renders identical restoration SQL from independent fresh migration replays" do
    outputs = 2.times.map do
      DisposableMigrationDatabase.open do |database|
        database.migrate!
        database.with_active_record_connection do
          Identity::Infrastructure::Persistence::OwnerGovernancePolicyStructureDump.dump(
            connection: ActiveRecord::Base.connection
          )
        end
      end
    end

    expect(outputs.first).to eq(outputs.last)
    expect(outputs.first).to include(
      "gen_random_uuid()",
      "TIMESTAMPTZ '2026-12-16 03:20:27.763938+00'",
      "TIMESTAMPTZ '2026-12-16 03:20:27.958903+00'",
      "'provisional-v1'",
      "'qualified-majority-v2'"
    )
  end

  it "fails closed when the migration replay is missing required policy history" do
    DisposableMigrationDatabase.open do |database|
      database.migrate!
      database.execute(<<~SQL)
        ALTER TABLE public.owner_governance_policies
          DISABLE TRIGGER owner_governance_policies_protect_history;
        DELETE FROM public.owner_governance_policies;
      SQL

      expect do
        database.with_active_record_connection do
          Identity::Infrastructure::Persistence::OwnerGovernancePolicyStructureDump.dump(
            connection: ActiveRecord::Base.connection
          )
        end
      end.to raise_error(
        Identity::Infrastructure::Persistence::OwnerGovernancePolicyStructureDump::InvalidPolicyHistory,
        "Owner governance policy history is missing provisional-v1 and qualified-majority-v2"
      )
    end
  end

  it "rejects a missing provisional policy with an actionable error" do
    expect_invalid_history(
      [ valid_policy_rows.last ],
      "Owner governance policy history is missing provisional-v1"
    )
  end

  it "rejects null and malformed effective timestamps" do
    null_effective = valid_policy_rows
    null_effective.first["effective_from"] = nil
    expect_invalid_history(
      null_effective,
      "provisional-v1 effective_from must be a timestamp"
    )

    malformed_effective = valid_policy_rows
    malformed_effective.last["effective_from"] = "2026-12-16T03:20:27Z"
    expect_invalid_history(
      malformed_effective,
      "qualified-majority-v2 effective_from must be a timestamp"
    )
  end

  it "rejects a null provisional retirement timestamp" do
    rows = valid_policy_rows
    rows.first["retired_at"] = nil

    expect_invalid_history(rows, "provisional-v1 retired_at must be a timestamp")
  end

  it "rejects retirement before activation" do
    rows = valid_policy_rows
    rows.first["retired_at"] = rows.first.fetch("effective_from") - 1.second

    expect_invalid_history(
      rows,
      "provisional-v1 retired_at must be after effective_from"
    )
  end

  it "rejects overlapping policy lifetimes" do
    rows = valid_policy_rows
    rows.last["effective_from"] = rows.first.fetch("retired_at") - Rational(1, 1_000_000)

    expect_invalid_history(
      rows,
      "Owner governance policy history overlaps between provisional-v1 and qualified-majority-v2"
    )
  end

  it "rejects a gap between mandatory policy lifetimes" do
    rows = valid_policy_rows
    rows.last["effective_from"] = rows.first.fetch("retired_at") + Rational(1, 1_000_000)

    expect_invalid_history(
      rows,
      "Owner governance policy history has a gap between provisional-v1 and qualified-majority-v2"
    )
  end

  it "rejects duplicate policy versions" do
    rows = valid_policy_rows
    rows << rows.first.dup

    expect_invalid_history(
      rows,
      "Owner governance policy history contains duplicate version provisional-v1"
    )
  end

  it "rejects an invalid current-policy selection" do
    rows = valid_policy_rows
    rows.last["status"] = "retired"

    expect_invalid_history(
      rows,
      "qualified-majority-v2 must be the approved current policy"
    )
  end

  it "restores a positive provisional lifetime with continuous v2 activation" do
    policies = ActiveRecord::Base.connection.select_all(<<~SQL).to_a
      SELECT version, status
      FROM public.owner_governance_policies
      ORDER BY effective_from, version
    SQL
    expect(policies).to eq(
      [
        { "version" => "provisional-v1", "status" => "retired" },
        { "version" => "qualified-majority-v2", "status" => "approved" }
      ]
    )
    timeline = ActiveRecord::Base.connection.select_one(<<~SQL)
      SELECT
        to_char(
          provisional.effective_from AT TIME ZONE 'UTC',
          'YYYY-MM-DD"T"HH24:MI:SS.US"Z"'
        ) AS provisional_effective_from,
        to_char(
          provisional.retired_at AT TIME ZONE 'UTC',
          'YYYY-MM-DD"T"HH24:MI:SS.US"Z"'
        ) AS provisional_retired_at,
        provisional.effective_from < provisional.retired_at AS provisional_had_effective_lifetime,
        provisional.retired_at = current_policy.effective_from AS activation_is_continuous
      FROM public.owner_governance_policies AS provisional
      CROSS JOIN public.owner_governance_policies AS current_policy
      WHERE provisional.version = 'provisional-v1'
        AND current_policy.version = 'qualified-majority-v2'
    SQL

    expect(timeline).to eq(
      "provisional_effective_from" => "2026-12-16T03:20:27.763938Z",
      "provisional_retired_at" => "2026-12-16T03:20:27.958903Z",
      "provisional_had_effective_lifetime" => true,
      "activation_is_continuous" => true
    )
  end
end
