require "rails_helper"
require Rails.root.join("spec/support/disposable_migration_database")

RSpec.describe "Owner governance policy structure dump" do
  self.use_transactional_tests = false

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
      end.to raise_error(RuntimeError, /required Owner governance policy history/)
    end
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
