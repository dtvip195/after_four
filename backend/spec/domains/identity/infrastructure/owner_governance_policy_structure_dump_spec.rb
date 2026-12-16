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
      "statement_timestamp()",
      "'provisional-v1'",
      "'qualified-majority-v2'"
    )
  end
end
