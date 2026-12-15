require "rails_helper"
require Rails.root.join("spec/support/disposable_migration_database")

RSpec.describe "Permission Profile runtime authority migration" do
  MIGRATION_VERSION = "20261214270000"
  GUARDED_FUNCTIONS = %w[
    payment_financial_authority_is_current
    payment_refund_authority_is_current
    payment_review_authority_is_current
    reporting_daily_close_authority_is_current
  ].freeze
  AUTHORITY_SIGNATURE = [
    "character varying", *Array.new(5, "uuid"), "character varying", "character varying",
    *Array.new(3, "uuid"), "timestamp with time zone"
  ].join(", ").freeze

  it "removes and restores the helper and every guarded-function injection" do
    DisposableMigrationDatabase.open do |database|
      database.migrate!
      expect(database.migration_versions).to include(MIGRATION_VERSION)
      expect(helper_present?(database)).to be(true)
      expect(guarded_definitions(database)).to all(include("access_control_permission_profile_authority_is_current"))

      database.migrate_down!(version: MIGRATION_VERSION)
      expect(helper_present?(database)).to be(false)
      expect(guarded_definitions(database)).to all(
        satisfy { |definition| definition.exclude?("access_control_permission_profile_authority_is_current") }
      )

      database.migrate_up!(version: MIGRATION_VERSION)
      expect(helper_present?(database)).to be(true)
      expect(guarded_definitions(database)).to all(include("access_control_permission_profile_authority_is_current"))
    end
  end

  def helper_present?(database)
    database.query_value(<<~SQL) == "t"
      SELECT to_regprocedure(
        'public.access_control_permission_profile_authority_is_current(
          character varying, uuid, uuid, uuid, uuid, character varying, uuid,
          timestamp with time zone
        )'
      ) IS NOT NULL
    SQL
  end

  def guarded_definitions(database)
    GUARDED_FUNCTIONS.map do |name|
      database.query_value(<<~SQL)
        SELECT pg_get_functiondef(
          'public.#{name}(#{AUTHORITY_SIGNATURE})'::regprocedure
        )
      SQL
    end
  end
end
