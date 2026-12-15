class AddPasswordOwnerAssurance < ActiveRecord::Migration[8.1]
  def change
    change_table :owner_identities, bulk: true do |t|
      t.integer :failed_password_attempts, null: false, default: 0
      t.datetime :password_locked_at
    end
    add_check_constraint :owner_identities,
      "failed_password_attempts >= 0",
      name: "owner_identities_failed_password_attempts_nonnegative"

    create_table :owner_password_reauthentications, id: :uuid do |t|
      t.uuid :owner_identity_id, null: false
      t.uuid :owner_authentication_session_id, null: false
      t.string :action_code, null: false, limit: 120
      t.uuid :target_id
      t.string :command_intent_digest, limit: 64
      t.datetime :verified_at, null: false
      t.datetime :expires_at, null: false
      t.datetime :consumed_at
      t.uuid :consumption_reference
      t.timestamps
    end
    add_foreign_key :owner_password_reauthentications, :owner_identities,
      on_delete: :restrict
    add_foreign_key :owner_password_reauthentications, :owner_authentication_sessions,
      on_delete: :restrict
    add_index :owner_password_reauthentications,
      [ :owner_authentication_session_id, :action_code, :target_id ],
      name: "ix_owner_password_reauthentication_lookup"
    add_check_constraint :owner_password_reauthentications,
      "action_code ~ '^[a-z][a-z0-9_.:-]{2,119}$'",
      name: "owner_password_reauthentications_action_format"
    add_check_constraint :owner_password_reauthentications,
      "command_intent_digest IS NULL OR command_intent_digest ~ '^[0-9a-f]{64}$'",
      name: "owner_password_reauthentications_intent_digest_format"
    add_check_constraint :owner_password_reauthentications,
      "expires_at > verified_at",
      name: "owner_password_reauthentications_positive_window"
    add_check_constraint :owner_password_reauthentications,
      "(consumed_at IS NULL) = (consumption_reference IS NULL)",
      name: "owner_password_reauthentications_consumption_pair"
  end
end
