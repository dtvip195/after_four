require "rails_helper"

RSpec.describe "Catalog operation registry" do
  it "matches every runtime-permitted operation to the PostgreSQL allowlist and Audit contract" do
    registry = Catalog::Application::OperationRegistry
    function_definition = ActiveRecord::Base.connection.select_value(<<~SQL)
      SELECT pg_get_functiondef(
        'public.catalog_open_runtime_mutation(varchar, varchar, uuid, uuid, uuid, uuid, uuid, uuid, uuid, varchar, uuid, varchar, timestamptz)'::regprocedure
      )
    SQL
    database_operations = function_definition
      .match(/required_capability := CASE p_operation(?<allowlist>.*?)ELSE NULL/m)
      .named_captures
      .fetch("allowlist")
      .scan(/WHEN '([^']+)' THEN/)
      .flatten
    audit_target_types = Platform::AuditEvidence::Infrastructure::CatalogIntegrityRegistrations::TARGETS
      .values
      .map(&:last)

    expect(database_operations).to match_array(registry.runtime_codes)
    expect(registry::ENTRIES.values.select(&:runtime_permitted).map(&:target_type).uniq)
      .to all(be_in(audit_target_types))
    expect(registry.fetch(:price_publish).runtime_permitted).to be(true)
    expect(registry.fetch(:price_cancel_published).runtime_permitted).to be(false)
    expect(registry.keys).not_to include(:product_transition)
  end
end
