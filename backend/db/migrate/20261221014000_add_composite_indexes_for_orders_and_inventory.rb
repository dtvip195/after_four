class AddCompositeIndexesForOrdersAndInventory < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  def up
    add_index :orders,
      %i[branch_id created_at id],
      order: { created_at: :desc, id: :desc },
      name: "ix_orders_branch_created_desc",
      algorithm: :concurrently,
      if_not_exists: true

    add_index :orders,
      %i[branch_id status created_at id],
      order: { created_at: :desc, id: :desc },
      name: "ix_orders_branch_status_created_desc",
      algorithm: :concurrently,
      if_not_exists: true

    add_index :inventory_movements,
      %i[branch_id inventory_material_id recorded_at id],
      order: { recorded_at: :desc, id: :desc },
      name: "ix_inventory_movements_branch_material_recorded_desc",
      algorithm: :concurrently,
      if_not_exists: true
  end

  def down
    remove_index :inventory_movements,
      name: "ix_inventory_movements_branch_material_recorded_desc",
      algorithm: :concurrently,
      if_exists: true

    remove_index :orders,
      name: "ix_orders_branch_status_created_desc",
      algorithm: :concurrently,
      if_exists: true

    remove_index :orders,
      name: "ix_orders_branch_created_desc",
      algorithm: :concurrently,
      if_exists: true
  end
end
