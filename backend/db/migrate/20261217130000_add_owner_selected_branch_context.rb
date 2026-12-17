class AddOwnerSelectedBranchContext < ActiveRecord::Migration[8.1]
  def up
    add_column :owner_authentication_sessions, :selected_branch_id, :uuid
    add_index :owner_authentication_sessions, :selected_branch_id,
      name: "ix_owner_sessions_selected_branch"
    add_check_constraint :owner_authentication_sessions,
      "selected_branch_id IS NULL OR brand_id IS NOT NULL",
      name: "owner_session_selected_branch_requires_brand"
    execute <<~SQL
      ALTER TABLE owner_authentication_sessions
        ADD CONSTRAINT fk_owner_sessions_selected_branch_brand
        FOREIGN KEY (selected_branch_id, brand_id)
        REFERENCES branches(id, brand_id)
        ON DELETE RESTRICT;
    SQL
  end

  def down
    execute <<~SQL
      ALTER TABLE owner_authentication_sessions
        DROP CONSTRAINT IF EXISTS fk_owner_sessions_selected_branch_brand;
    SQL
    remove_check_constraint :owner_authentication_sessions,
      name: "owner_session_selected_branch_requires_brand"
    remove_index :owner_authentication_sessions,
      name: "ix_owner_sessions_selected_branch"
    remove_column :owner_authentication_sessions, :selected_branch_id
  end
end
