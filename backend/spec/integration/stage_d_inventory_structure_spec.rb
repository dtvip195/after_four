require "rails_helper"

RSpec.describe "Stage D Inventory schema" do
  it "loads the complete additive schema with append-only evidence controls" do
    connection = ActiveRecord::Base.connection
    expected_tables = %w[
      inventory_materials inventory_suppliers inventory_recipe_versions
      inventory_recipe_components inventory_positions inventory_movements
      inventory_goods_receipts inventory_goods_receipt_lines inventory_stocktakes
      inventory_stocktake_lines inventory_consumptions inventory_consumption_lines
      inventory_waste_events inventory_audit_events
    ]
    expect(expected_tables).to all(satisfy { |table| connection.data_source_exists?(table) })
    expect(connection.select_value(<<~SQL)).to eq("8")
      SELECT COUNT(*)::text
      FROM pg_trigger
      WHERE NOT tgisinternal
        AND tgname IN (
          'inventory_movements_immutable',
          'inventory_goods_receipts_immutable',
          'inventory_goods_receipt_lines_immutable',
          'inventory_stocktake_lines_immutable',
          'inventory_consumptions_immutable',
          'inventory_consumption_lines_immutable',
          'inventory_waste_events_immutable',
          'inventory_audit_events_immutable'
        )
    SQL
    expect(connection.select_value(<<~SQL)).to eq("1")
      SELECT COUNT(*)::text
      FROM schema_migrations
      WHERE version = '20261213030000'
    SQL
  end
end
