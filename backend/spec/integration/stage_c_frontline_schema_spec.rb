require "rails_helper"

RSpec.describe "Stage C frontline service operations schema" do
  it "records the migration and installs the bounded evidence tables and constraints" do
    expect(ActiveRecord::Base.connection.select_value(<<~SQL)).to eq("1")
      SELECT COUNT(*)::text
      FROM schema_migrations
      WHERE version = '20261213020000'
    SQL

    tables = %w[
      order_table_reference_changes catalog_branch_availability_events
      preparation_handoffs preparation_handoff_events operations_print_jobs
      operations_print_job_events
    ]
    expect(tables).to all(satisfy do |table|
      ActiveRecord::Base.connection.data_source_exists?(table)
    end)

    constraints = ActiveRecord::Base.connection.select_values(<<~SQL)
      SELECT conname
      FROM pg_constraint
      WHERE conname IN (
        'orders_table_reference_shape',
        'preparation_tickets_service_location_shape',
        'order_table_reference_changes_shape',
        'catalog_branch_availability_events_shape',
        'preparation_handoffs_lifecycle_shape',
        'preparation_handoff_events_shape',
        'operations_print_jobs_shape',
        'operations_print_job_events_shape'
      )
    SQL
    expect(constraints).to contain_exactly(
      "orders_table_reference_shape",
      "preparation_tickets_service_location_shape",
      "order_table_reference_changes_shape",
      "catalog_branch_availability_events_shape",
      "preparation_handoffs_lifecycle_shape",
      "preparation_handoff_events_shape",
      "operations_print_jobs_shape",
      "operations_print_job_events_shape"
    )

    reason_constraints = ActiveRecord::Base.connection.select_rows(<<~SQL).to_h
      SELECT conname, pg_get_constraintdef(oid)
      FROM pg_constraint
      WHERE conname IN (
        'order_table_reference_changes_shape',
        'catalog_branch_availability_events_shape',
        'preparation_handoff_events_shape',
        'operations_print_jobs_shape',
        'operations_print_job_events_shape'
      )
    SQL
    expect(reason_constraints.fetch("order_table_reference_changes_shape"))
      .to include("reason IS NOT NULL")
    expect(reason_constraints.fetch("catalog_branch_availability_events_shape"))
      .to include("reason IS NOT NULL")
    expect(reason_constraints.fetch("preparation_handoff_events_shape"))
      .to include("reason IS NOT NULL")
    expect(reason_constraints.fetch("operations_print_jobs_shape"))
      .to include("reprint_reason IS NOT NULL")
    expect(reason_constraints.fetch("operations_print_job_events_shape"))
      .to include("reason IS NOT NULL")

    idempotency_indexes = ActiveRecord::Base.connection.select_rows(<<~SQL).to_h
      SELECT indexname, indexdef
      FROM pg_indexes
      WHERE schemaname = 'public'
        AND indexname IN (
          'uq_preparation_handoff_events_request',
          'uq_operations_print_job_events_request'
        )
    SQL
    expect(idempotency_indexes.fetch("uq_preparation_handoff_events_request"))
      .to include("(branch_id, event_type, idempotency_key)")
    expect(idempotency_indexes.fetch("uq_operations_print_job_events_request"))
      .to include("(branch_id, event_type, idempotency_key)")
  end

  it "extends the existing Catalog runtime boundary without weakening other operations" do
    open_definition = function_definition(
      "public.catalog_open_runtime_mutation(" \
        "varchar,varchar,uuid,uuid,uuid,uuid,uuid,uuid,uuid,varchar,uuid,varchar,timestamptz)"
    )
    guard_definition = function_definition("public.catalog_guard_runtime_mutation()")
    current_definition = function_definition("public.catalog_runtime_authorization_is_current(uuid)")

    expect(open_definition).to include(
      "WHEN 'availability_transition' THEN 'pos.catalog.availability.manage'",
      "access_control_business_authority_is_current",
      "p_authority_kind",
      "p_assurance_reference IS DISTINCT FROM p_membership_reference"
    )
    expect(guard_definition).to include(
      "WHEN 'availability_transition' THEN",
      "ARRAY['available', 'lock_version', 'updated_at']"
    )
    expect(current_definition).to include(
      "workforce_branch_memberships AS memberships",
      "permission_grants AS grants",
      "contexts.assurance_reference = contexts.membership_reference"
    )
    expect(open_definition).to include(
      "WHEN 'assortment_upsert' THEN 'catalog.branch_assortment.manage'",
      "WHEN 'menu_publish' THEN 'catalog.branch_menu.publish'"
    )
  end

  it "protects Stage C fact history with immutable database triggers" do
    trigger_names = ActiveRecord::Base.connection.select_values(<<~SQL)
      SELECT tgname
      FROM pg_trigger
      WHERE NOT tgisinternal
        AND tgname IN (
          'order_table_reference_changes_immutable',
          'catalog_branch_availability_events_immutable',
          'preparation_handoff_events_immutable',
          'operations_print_job_events_immutable'
        )
    SQL
    expect(trigger_names).to contain_exactly(
      "order_table_reference_changes_immutable",
      "catalog_branch_availability_events_immutable",
      "preparation_handoff_events_immutable",
      "operations_print_job_events_immutable"
    )
  end

  def function_definition(signature)
    ActiveRecord::Base.connection.select_value(
      "SELECT pg_get_functiondef('#{signature}'::regprocedure)"
    )
  end
end
