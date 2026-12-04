class HardenPos2dCommercialEvidence < ActiveRecord::Migration[8.1]
  def up
    add_column :order_operation_receipts, :result_metadata, :jsonb, null: false, default: {}
    add_check_constraint :order_operation_receipts,
      "jsonb_typeof(result_metadata) = 'object'",
      name: "order_operation_receipts_metadata_object"

    execute <<~SQL
      ALTER TABLE public.order_items
        ALTER COLUMN quote_evaluated_at TYPE timestamptz
          USING quote_evaluated_at AT TIME ZONE 'UTC',
        ALTER COLUMN quote_accepted_at TYPE timestamptz
          USING quote_accepted_at AT TIME ZONE 'UTC',
        ALTER COLUMN confirmed_at TYPE timestamptz
          USING confirmed_at AT TIME ZONE 'UTC';

      ALTER TABLE public.order_operation_receipts
        ALTER COLUMN occurred_at TYPE timestamptz
          USING occurred_at AT TIME ZONE 'UTC';
    SQL

    add_check_constraint :order_items,
      "isfinite(quote_evaluated_at) AND isfinite(quote_accepted_at) " \
        "AND (confirmed_at IS NULL OR isfinite(confirmed_at))",
      name: "order_items_evidence_timestamps_finite"
    add_check_constraint :order_operation_receipts,
      "isfinite(occurred_at)",
      name: "order_operation_receipts_occurred_at_finite"
  end

  def down
    raise ActiveRecord::IrreversibleMigration,
      "commercial evidence timestamps and operation replay metadata must be retained"
  end
end
