class RemoveOwnerWebauthnHandle < ActiveRecord::Migration[8.1]
  def up
    remove_index :owner_identities, name: "uq_owner_identities_webauthn_handle",
      if_exists: true
    remove_column :owner_identities, :webauthn_user_handle, if_exists: true
  end

  def down
    raise ActiveRecord::IrreversibleMigration,
      "Owner WebAuthn identity was intentionally removed from ordinary-account authentication"
  end
end
