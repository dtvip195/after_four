class CompleteOwnerAndWorkforceLifecycles < ActiveRecord::Migration[8.1]
  def up
    extend_owner_authentication
    extend_owner_governance
    create_workforce_invitation_delegations
    extend_platform_audit_actors
  end

  def down
    restore_platform_audit_actors
    remove_workforce_invitation_delegations
    restore_owner_governance
    restore_owner_authentication
  end

  private

  def extend_platform_audit_actors
    remove_check_constraint :platform_administration_events,
      name: "platform_administration_events_actor_type"
    add_check_constraint :platform_administration_events,
      "actor_type IN ('platform_root', 'brand_owner', 'workforce_user', 'system', 'anonymous')",
      name: "platform_administration_events_actor_type"
  end

  def restore_platform_audit_actors
    if select_value(<<~SQL).to_i.positive?
      SELECT COUNT(*) FROM public.platform_administration_events
      WHERE actor_type = 'workforce_user'
    SQL
      raise ActiveRecord::IrreversibleMigration,
        "workforce-user administration audit history exists"
    end
    remove_check_constraint :platform_administration_events,
      name: "platform_administration_events_actor_type"
    add_check_constraint :platform_administration_events,
      "actor_type IN ('platform_root', 'brand_owner', 'system', 'anonymous')",
      name: "platform_administration_events_actor_type"
  end

  def extend_owner_authentication
    create_table :owner_recovery_grants, id: :uuid do |t|
      t.uuid :owner_identity_id, null: false
      t.uuid :membership_proposal_id
      t.uuid :authorized_by_root_id, null: false
      t.text :reason, null: false
      t.string :token_digest, null: false, limit: 64
      t.string :status, null: false, default: "ready", limit: 24
      t.datetime :expires_at, null: false
      t.datetime :completed_at
      t.datetime :revoked_at
      t.timestamps
    end
    add_foreign_key :owner_recovery_grants, :owner_identities, on_delete: :restrict
    add_foreign_key :owner_recovery_grants, :owner_membership_proposals,
      column: :membership_proposal_id, on_delete: :restrict
    add_foreign_key :owner_recovery_grants, :platform_root_identities,
      column: :authorized_by_root_id, on_delete: :restrict
    add_index :owner_recovery_grants, :membership_proposal_id, unique: true,
      name: "uq_owner_recovery_grant_proposal"
    add_index :owner_recovery_grants, :token_digest, unique: true,
      name: "uq_owner_recovery_grant_token"
    add_check_constraint :owner_recovery_grants,
      "token_digest ~ '^[0-9a-f]{64}$'",
      name: "owner_recovery_grant_digest_format"
    add_check_constraint :owner_recovery_grants,
      "status IN ('ready', 'completed', 'revoked', 'expired')",
      name: "owner_recovery_grant_status_allowed"

    add_column :owner_webauthn_ceremonies, :target_id, :uuid
    add_column :owner_webauthn_ceremonies, :verification_started_at, :datetime
    add_column :owner_webauthn_ceremonies, :owner_recovery_grant_id, :uuid
    add_foreign_key :owner_webauthn_ceremonies, :owner_recovery_grants,
      on_delete: :restrict
    remove_check_constraint :owner_webauthn_ceremonies,
      name: "owner_ceremony_purpose_allowed"
    add_check_constraint :owner_webauthn_ceremonies,
      "purpose IN ('invitation_registration', 'authentication', 'step_up', " \
      "'factor_registration', 'recovery_registration')",
      name: "owner_ceremony_purpose_allowed"

    add_column :owner_webauthn_credentials, :owner_recovery_grant_id, :uuid
    add_foreign_key :owner_webauthn_credentials, :owner_recovery_grants,
      on_delete: :restrict
    add_index :owner_webauthn_credentials, :owner_recovery_grant_id,
      name: "ix_owner_credentials_recovery_grant"
  end

  def restore_owner_authentication
    remove_index :owner_webauthn_credentials,
      name: "ix_owner_credentials_recovery_grant"
    remove_foreign_key :owner_webauthn_credentials,
      column: :owner_recovery_grant_id
    remove_column :owner_webauthn_credentials, :owner_recovery_grant_id
    remove_check_constraint :owner_webauthn_ceremonies,
      name: "owner_ceremony_purpose_allowed"
    add_check_constraint :owner_webauthn_ceremonies,
      "purpose IN ('invitation_registration', 'authentication', 'step_up', 'factor_registration')",
      name: "owner_ceremony_purpose_allowed"
    remove_foreign_key :owner_webauthn_ceremonies,
      column: :owner_recovery_grant_id
    remove_columns :owner_webauthn_ceremonies,
      :owner_recovery_grant_id, :verification_started_at, :target_id
    drop_table :owner_recovery_grants
  end

  def extend_owner_governance
    remove_check_constraint :owner_membership_proposals,
      name: "owner_membership_proposals_action"
    add_check_constraint :owner_membership_proposals,
      "action IN ('add', 'suspend', 'remove', 'depart', 'recover')",
      name: "owner_membership_proposals_action"
  end

  def restore_owner_governance
    if select_value(<<~SQL).to_i.positive?
      SELECT COUNT(*) FROM public.owner_membership_proposals
      WHERE action IN ('depart', 'recover')
    SQL
      raise ActiveRecord::IrreversibleMigration,
        "owner departure or recovery governance history exists"
    end
    remove_check_constraint :owner_membership_proposals,
      name: "owner_membership_proposals_action"
    add_check_constraint :owner_membership_proposals,
      "action IN ('add', 'suspend', 'remove')",
      name: "owner_membership_proposals_action"
  end

  def create_workforce_invitation_delegations
    create_table :workforce_invitation_delegations, id: :uuid do |t|
      t.uuid :brand_id, null: false
      t.uuid :organization_id, null: false
      t.uuid :branch_id, null: false
      t.uuid :manager_user_id, null: false
      t.uuid :granted_by_membership_id, null: false
      t.string :status, null: false, default: "active", limit: 24
      t.datetime :expires_at, null: false
      t.datetime :revoked_at
      t.string :revocation_reason, limit: 160
      t.timestamps
    end
    add_foreign_key :workforce_invitation_delegations, :brands, on_delete: :restrict
    add_foreign_key :workforce_invitation_delegations, :organizations,
      column: [ :organization_id, :brand_id ],
      primary_key: [ :id, :brand_id ],
      name: "fk_workforce_delegations_organization_brand",
      on_delete: :restrict
    add_foreign_key :workforce_invitation_delegations, :branches,
      column: [ :branch_id, :organization_id, :brand_id ],
      primary_key: [ :id, :organization_id, :brand_id ],
      name: "fk_workforce_delegations_branch_scope",
      on_delete: :restrict
    add_foreign_key :workforce_invitation_delegations, :users,
      column: [ :manager_user_id, :organization_id ],
      primary_key: [ :id, :organization_id ],
      name: "fk_workforce_delegations_manager_scope",
      on_delete: :restrict
    add_foreign_key :workforce_invitation_delegations, :brand_owner_memberships,
      column: :granted_by_membership_id,
      on_delete: :restrict
    add_index :workforce_invitation_delegations,
      [ :manager_user_id, :branch_id ], unique: true,
      where: "status = 'active'",
      name: "uq_workforce_active_manager_delegation"
    add_check_constraint :workforce_invitation_delegations,
      "status IN ('active', 'revoked', 'expired')",
      name: "workforce_invitation_delegation_status"

    add_column :workforce_access_invitations, :issued_by_user_id, :uuid
    add_column :workforce_access_invitations, :invitation_delegation_id, :uuid
    add_foreign_key :workforce_access_invitations, :users,
      column: :issued_by_user_id, on_delete: :restrict
    add_foreign_key :workforce_access_invitations,
      :workforce_invitation_delegations,
      column: :invitation_delegation_id, on_delete: :restrict
    add_check_constraint :workforce_access_invitations,
      "(issued_by_user_id IS NULL) = (invitation_delegation_id IS NULL)",
      name: "workforce_invitation_delegated_actor_pair"
  end

  def remove_workforce_invitation_delegations
    if select_value(<<~SQL).to_i.positive?
      SELECT COUNT(*) FROM public.workforce_access_invitations
      WHERE invitation_delegation_id IS NOT NULL
    SQL
      raise ActiveRecord::IrreversibleMigration,
        "delegated workforce invitation history exists"
    end
    remove_check_constraint :workforce_access_invitations,
      name: "workforce_invitation_delegated_actor_pair"
    remove_foreign_key :workforce_access_invitations,
      column: :invitation_delegation_id
    remove_foreign_key :workforce_access_invitations,
      column: :issued_by_user_id
    remove_columns :workforce_access_invitations,
      :invitation_delegation_id, :issued_by_user_id
    drop_table :workforce_invitation_delegations
  end
end
