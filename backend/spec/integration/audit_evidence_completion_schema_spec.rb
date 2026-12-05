require "rails_helper"

RSpec.describe "Audit Evidence completion schema" do
  it "registers the exact first producer contract as immutable catalog data" do
    row = ActiveRecord::Base.connection.select_one(<<~SQL)
      SELECT registration_id::text, producer_key, event_type, event_version,
             session_reference_mode, target_reference_mode, target_type,
             correlation_mode, causation_mode, allowed_outcomes,
             allowed_metadata_keys, required_metadata_keys, failure_class
      FROM organization_audit_event_catalog
      WHERE registration_id = 'a4000000-0000-4000-8000-000000000001'::uuid
    SQL

    expect(row).to include(
      "producer_key" => "workforce.employee_administration",
      "event_type" => "workforce.employee.created",
      "event_version" => 1,
      "session_reference_mode" => "required",
      "target_reference_mode" => "required",
      "target_type" => "workforce.employee",
      "correlation_mode" => "required",
      "causation_mode" => "forbidden",
      "failure_class" => "security_critical"
    )
  end

  it "rejects TRUNCATE for legacy Branch and Organization evidence" do
    expect do
      ActiveRecord::Base.transaction(requires_new: true) do
        ActiveRecord::Base.connection.execute("TRUNCATE audit_events")
      end
    end.to raise_error(
      ActiveRecord::StatementInvalid,
      /append-only|foreign key constraint/
    )
    expect do
      ActiveRecord::Base.transaction(requires_new: true) do
        ActiveRecord::Base.connection.execute("TRUNCATE organization_audit_events")
      end
    end.to raise_error(ActiveRecord::StatementInvalid, /append-only/)
  end

  it "hardens the legacy mutation function search path and direct execution privilege" do
    row = ActiveRecord::Base.connection.select_one(<<~SQL)
      SELECT prosecdef,
             has_function_privilege('public', oid, 'EXECUTE') AS public_execute,
             array_to_string(proconfig, ',') AS configuration
      FROM pg_proc
      WHERE oid = 'public.prevent_audit_event_mutation()'::regprocedure
    SQL

    expect(row.fetch("prosecdef")).to be(false)
    expect(row.fetch("configuration")).to include("search_path=pg_catalog, public")
    expect(row.fetch("public_execute")).to be(false)
  end
end
