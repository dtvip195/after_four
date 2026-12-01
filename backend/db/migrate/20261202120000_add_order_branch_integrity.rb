class AddOrderBranchIntegrity < ActiveRecord::Migration[8.1]
  CONSTRAINT_NAME = "fk_orders_branch"

  def up
    orphan_count = select_value(<<~SQL).to_i
      SELECT COUNT(*)
      FROM orders
      LEFT JOIN branches ON branches.id = orders.branch_id
      WHERE branches.id IS NULL
    SQL
    if orphan_count.positive?
      raise ActiveRecord::MigrationError,
        "cannot add #{CONSTRAINT_NAME}: #{orphan_count} Order Branch references do not exist"
    end

    add_foreign_key :orders, :branches,
      column: :branch_id,
      name: CONSTRAINT_NAME,
      on_delete: :restrict,
      on_update: :restrict,
      validate: false
    validate_foreign_key :orders, :branches, name: CONSTRAINT_NAME
  end

  def down
    remove_foreign_key :orders, name: CONSTRAINT_NAME
  end
end
