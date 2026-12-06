class LinkRootRecoveryCredentials < ActiveRecord::Migration[8.1]
  def up
    add_column :platform_root_webauthn_ceremonies, :target_id, :uuid
    add_column :platform_root_webauthn_ceremonies, :verification_started_at, :datetime

    add_index :platform_root_recovery_requests,
      [ :id, :platform_root_identity_id ], unique: true,
      name: "uq_platform_root_recovery_request_identity"
    add_column :platform_root_webauthn_credentials, :recovery_request_id, :uuid
    add_index :platform_root_webauthn_credentials, :recovery_request_id,
      name: "ix_platform_root_credentials_recovery_request"
    add_foreign_key :platform_root_webauthn_credentials,
      :platform_root_recovery_requests,
      column: [ :recovery_request_id, :platform_root_identity_id ],
      primary_key: [ :id, :platform_root_identity_id ],
      name: "fk_platform_root_credentials_recovery_request",
      on_delete: :restrict
  end

  def down
    remove_foreign_key :platform_root_webauthn_credentials,
      name: "fk_platform_root_credentials_recovery_request"
    remove_index :platform_root_webauthn_credentials,
      name: "ix_platform_root_credentials_recovery_request"
    remove_column :platform_root_webauthn_credentials, :recovery_request_id
    remove_index :platform_root_recovery_requests,
      name: "uq_platform_root_recovery_request_identity"
    remove_column :platform_root_webauthn_ceremonies, :verification_started_at
    remove_column :platform_root_webauthn_ceremonies, :target_id
  end
end
