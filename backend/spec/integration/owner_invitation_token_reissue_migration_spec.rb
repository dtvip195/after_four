require "rails_helper"
require_relative "../support/disposable_migration_database"

RSpec.describe "Owner invitation token reissue migration" do
  PREVIOUS_VERSION = "20261207002000"
  REISSUE_VERSION = "20261207003000"

  it "adds generation and superseded-delivery support and round-trips without evidence" do
    DisposableMigrationDatabase.open do |database|
      database.migrate!(target: PREVIOUS_VERSION)
      before = database.semantic_schema

      database.migrate_up!(version: REISSUE_VERSION)

      expect(database.query_rows(<<~SQL)).to contain_exactly([ "token_generation", "1", "NO" ])
        SELECT column_name, column_default, is_nullable
        FROM information_schema.columns
        WHERE table_schema = 'public'
          AND table_name = 'owner_invitations'
          AND column_name = 'token_generation'
      SQL
      expect(database.query_value(<<~SQL)).to include("superseded")
        SELECT pg_get_constraintdef(oid)
        FROM pg_constraint
        WHERE conname = 'platform_notification_email_status_allowed'
      SQL

      database.migrate_down!(version: REISSUE_VERSION)
      expect(database.semantic_schema).to eq(before)
    end
  end
end
