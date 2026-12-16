class ReworkBrandAccountsAndPermissions < ActiveRecord::Migration[8.1]
  def up
    execute <<~SQL
      DO $block$
      BEGIN
        IF EXISTS (
          SELECT 1
          FROM brand_owner_memberships
          WHERE status IN ('active', 'suspended')
          GROUP BY owner_identity_id
          HAVING count(DISTINCT brand_id) > 1
        ) THEN
          RAISE EXCEPTION 'Owner migration blocked: an Owner has retained memberships in multiple Brands';
        END IF;
      END
      $block$
    SQL

    change_column_null :brands, :organization_id, true
    change_column_null :branches, :organization_id, true

    change_table :owner_identities, bulk: true do |t|
      t.string :owner_code, limit: 100
      t.string :password_digest, limit: 255
      t.datetime :password_changed_at
    end
    execute <<~SQL
      UPDATE owner_identities
      SET owner_code = 'owner-' || left(replace(id::text, '-', ''), 12)
      WHERE owner_code IS NULL
    SQL
    change_column_null :owner_identities, :owner_code, false
    add_index :owner_identities, "lower(owner_code)", unique: true,
      name: "uq_owner_identities_owner_code"
    add_check_constraint :owner_identities,
      "owner_code ~ '^[A-Za-z0-9][A-Za-z0-9._-]{2,99}$'",
      name: "owner_identities_owner_code_format"

    create_table :owner_brand_assignments, id: :uuid do |t|
      t.uuid :owner_identity_id, null: false
      t.uuid :brand_id, null: false
      t.string :status, null: false, default: "active", limit: 24
      t.datetime :assigned_at, null: false
      t.datetime :suspended_at
      t.datetime :ended_at
      t.string :end_reason, limit: 160
      t.string :assigned_by_type, null: false, limit: 24
      t.uuid :assigned_by_id, null: false
      t.integer :lock_version, null: false, default: 0
      t.timestamps
    end
    add_foreign_key :owner_brand_assignments, :owner_identities, on_delete: :restrict
    add_foreign_key :owner_brand_assignments, :brands, on_delete: :restrict
    add_index :owner_brand_assignments, :owner_identity_id, unique: true,
      name: "uq_owner_single_brand_assignment"
    add_index :owner_brand_assignments, [ :brand_id, :status ],
      name: "ix_owner_brand_assignments_brand_status"
    add_check_constraint :owner_brand_assignments,
      "status IN ('active', 'suspended', 'ended')",
      name: "owner_brand_assignments_status"
    add_check_constraint :owner_brand_assignments,
      "assigned_by_type IN ('platform_root', 'system_migration')",
      name: "owner_brand_assignments_actor_type"
    add_check_constraint :owner_brand_assignments,
      "(status = 'active' AND suspended_at IS NULL AND ended_at IS NULL) OR " \
        "(status = 'suspended' AND suspended_at IS NOT NULL AND ended_at IS NULL) OR " \
        "(status = 'ended' AND ended_at IS NOT NULL)",
      name: "owner_brand_assignments_lifecycle"

    execute <<~SQL
      INSERT INTO owner_brand_assignments (
        id, owner_identity_id, brand_id, status, assigned_at, suspended_at,
        assigned_by_type, assigned_by_id, created_at, updated_at
      )
      SELECT
        (array_agg(memberships.id ORDER BY
          CASE memberships.status WHEN 'active' THEN 0 ELSE 1 END,
          memberships.effective_from DESC NULLS LAST, memberships.id))[1],
        memberships.owner_identity_id,
        (array_agg(memberships.brand_id ORDER BY memberships.brand_id))[1],
        CASE WHEN bool_or(memberships.status = 'active') THEN 'active' ELSE 'suspended' END,
        COALESCE(min(memberships.effective_from), min(memberships.created_at)),
        CASE WHEN bool_or(memberships.status = 'active') THEN NULL ELSE statement_timestamp() END,
        'system_migration', '00000000-0000-0000-0000-000000000001'::uuid,
        statement_timestamp(), statement_timestamp()
      FROM brand_owner_memberships AS memberships
      WHERE memberships.status IN ('active', 'suspended')
      GROUP BY memberships.owner_identity_id
      HAVING count(DISTINCT memberships.brand_id) = 1
    SQL

    change_column_null :owner_authentication_sessions, :authenticated_credential_id, true
    change_table :owner_authentication_sessions, bulk: true do |t|
      t.uuid :owner_brand_assignment_id
      t.uuid :brand_id
      t.string :authentication_method, null: false, default: "legacy_webauthn", limit: 32
    end
    add_foreign_key :owner_authentication_sessions, :owner_brand_assignments, on_delete: :restrict
    add_foreign_key :owner_authentication_sessions, :brands, on_delete: :restrict
    add_check_constraint :owner_authentication_sessions,
      "authentication_method IN ('legacy_webauthn', 'password')",
      name: "owner_session_authentication_method"
    add_check_constraint :owner_authentication_sessions,
      "(authentication_method = 'legacy_webauthn' AND authenticated_credential_id IS NOT NULL " \
        "AND owner_brand_assignment_id IS NULL AND brand_id IS NULL) OR " \
        "(authentication_method = 'password' AND authenticated_credential_id IS NULL " \
        "AND owner_brand_assignment_id IS NOT NULL AND brand_id IS NOT NULL)",
      name: "owner_session_authentication_evidence"

    change_table :users, bulk: true do |t|
      t.uuid :brand_id
      t.string :account_name, limit: 120
      t.string :classification, limit: 24
      t.integer :security_version, null: false, default: 1
    end
    execute <<~SQL
      UPDATE users
      SET brand_id = organizations.brand_id,
          account_name = users.username,
          classification = CASE
            WHEN EXISTS (
              SELECT 1 FROM role_assignments
              WHERE role_assignments.user_id = users.id
                AND role_assignments.role_code = 'branch_manager'
                AND role_assignments.terminated_at IS NULL
            ) THEN 'manager'
            ELSE 'staff'
          END
      FROM organizations
      WHERE organizations.id = users.organization_id
    SQL
    execute <<~SQL
      DO $block$
      BEGIN
        IF EXISTS (SELECT 1 FROM users WHERE brand_id IS NULL) THEN
          RAISE EXCEPTION 'Brand migration blocked: at least one workforce account has no deterministic Organization-to-Brand mapping';
        END IF;
      END
      $block$
    SQL
    change_column_null :users, :brand_id, false
    change_column_null :users, :account_name, false
    change_column_null :users, :classification, false
    change_column_null :users, :organization_id, true
    add_foreign_key :users, :brands, on_delete: :restrict
    add_index :users, [ :id, :brand_id ], unique: true, name: "uq_users_id_brand"
    add_index :users, "brand_id, lower(username)", unique: true,
      name: "uq_users_brand_account_identifier"
    add_check_constraint :users,
      "username ~ '^[A-Za-z0-9][A-Za-z0-9._-]{2,99}$'",
      name: "users_account_identifier_format"
    add_check_constraint :users,
      "classification IN ('manager', 'staff')",
      name: "users_classification"
    add_check_constraint :users,
      "security_version > 0",
      name: "users_security_version_positive"

    create_table :permission_profiles, id: :uuid do |t|
      t.uuid :brand_id, null: false
      t.string :name, null: false, limit: 120
      t.text :description, null: false
      t.string :status, null: false, default: "draft", limit: 24
      t.integer :lock_version, null: false, default: 0
      t.timestamps
    end
    add_foreign_key :permission_profiles, :brands, on_delete: :restrict
    add_index :permission_profiles, "brand_id, lower(name)", unique: true,
      where: "status <> 'archived'", name: "uq_active_permission_profile_name"
    add_index :permission_profiles, [ :id, :brand_id ], unique: true,
      name: "uq_permission_profiles_id_brand"
    add_check_constraint :permission_profiles,
      "status IN ('draft', 'active', 'archived')",
      name: "permission_profiles_status"
    add_check_constraint :permission_profiles,
      "length(btrim(name)) > 0 AND length(btrim(description)) > 0",
      name: "permission_profiles_content"

    create_table :permission_profile_revisions, id: :uuid do |t|
      t.uuid :permission_profile_id, null: false
      t.uuid :brand_id, null: false
      t.integer :version, null: false
      t.string :status, null: false, default: "draft", limit: 24
      t.uuid :created_by_owner_identity_id, null: false
      t.datetime :published_at
      t.datetime :superseded_at
      t.timestamps
    end
    add_foreign_key :permission_profile_revisions, :permission_profiles, on_delete: :restrict
    add_foreign_key :permission_profile_revisions, :brands, on_delete: :restrict
    add_foreign_key :permission_profile_revisions, :owner_identities,
      column: :created_by_owner_identity_id, on_delete: :restrict
    add_foreign_key :permission_profile_revisions, :permission_profiles,
      column: [ :permission_profile_id, :brand_id ], primary_key: [ :id, :brand_id ],
      name: "fk_permission_revisions_profile_brand", on_delete: :restrict
    add_index :permission_profile_revisions, [ :permission_profile_id, :version ], unique: true,
      name: "uq_permission_profile_revision_version"
    add_index :permission_profile_revisions, [ :id, :brand_id ], unique: true,
      name: "uq_permission_revisions_id_brand"
    add_check_constraint :permission_profile_revisions,
      "version > 0",
      name: "permission_profile_revisions_version_positive"
    add_check_constraint :permission_profile_revisions,
      "status IN ('draft', 'published', 'superseded')",
      name: "permission_profile_revisions_status"
    add_check_constraint :permission_profile_revisions,
      "(status = 'draft' AND published_at IS NULL AND superseded_at IS NULL) OR " \
        "(status = 'published' AND published_at IS NOT NULL AND superseded_at IS NULL) OR " \
        "(status = 'superseded' AND published_at IS NOT NULL AND superseded_at IS NOT NULL)",
      name: "permission_profile_revisions_lifecycle"

    create_table :permission_grants, id: :uuid do |t|
      t.uuid :permission_profile_revision_id, null: false
      t.string :capability_code, null: false, limit: 120
      t.timestamps
    end
    add_foreign_key :permission_grants, :permission_profile_revisions, on_delete: :cascade
    add_index :permission_grants,
      [ :permission_profile_revision_id, :capability_code ], unique: true,
      name: "uq_permission_revision_capability"
    add_check_constraint :permission_grants,
      "capability_code ~ '^[a-z][a-z0-9_.:-]{2,119}$'",
      name: "permission_grants_capability_format"

    create_table :report_permission_grants, id: :uuid do |t|
      t.uuid :permission_profile_revision_id, null: false
      t.string :report_category, null: false, limit: 32
      t.string :period_scope, null: false, limit: 24
      t.string :branch_scope, null: false, limit: 32
      t.timestamps
    end
    add_foreign_key :report_permission_grants, :permission_profile_revisions, on_delete: :cascade
    add_index :report_permission_grants,
      [ :permission_profile_revision_id, :report_category, :period_scope, :branch_scope ],
      unique: true, name: "uq_report_permission_dimension"
    add_check_constraint :report_permission_grants,
      "report_category IN ('sales', 'cashier_shift', 'preparation', 'staff', 'inventory_cost', 'all')",
      name: "report_permission_category"
    add_check_constraint :report_permission_grants,
      "period_scope IN ('daily', 'monthly', 'custom')",
      name: "report_permission_period"
    add_check_constraint :report_permission_grants,
      "branch_scope IN ('current_branch', 'assigned_branches', 'all_brand_branches')",
      name: "report_permission_branch_scope"

    create_table :workforce_branch_memberships, id: :uuid do |t|
      t.uuid :user_id, null: false
      t.uuid :brand_id, null: false
      t.uuid :branch_id, null: false
      t.uuid :permission_profile_revision_id, null: false
      t.string :status, null: false, default: "active", limit: 24
      t.datetime :assigned_at, null: false
      t.datetime :ended_at
      t.uuid :assigned_by_owner_identity_id, null: false
      t.string :end_reason, limit: 160
      t.integer :lock_version, null: false, default: 0
      t.timestamps
    end
    add_foreign_key :workforce_branch_memberships, :users, on_delete: :restrict
    add_foreign_key :workforce_branch_memberships, :brands, on_delete: :restrict
    add_foreign_key :workforce_branch_memberships, :branches, on_delete: :restrict
    add_foreign_key :workforce_branch_memberships, :permission_profile_revisions,
      on_delete: :restrict
    add_foreign_key :workforce_branch_memberships, :owner_identities,
      column: :assigned_by_owner_identity_id, on_delete: :restrict
    add_foreign_key :workforce_branch_memberships, :users,
      column: [ :user_id, :brand_id ], primary_key: [ :id, :brand_id ],
      name: "fk_workforce_memberships_user_brand", on_delete: :restrict
    add_foreign_key :workforce_branch_memberships, :branches,
      column: [ :branch_id, :brand_id ], primary_key: [ :id, :brand_id ],
      name: "fk_workforce_memberships_branch_brand", on_delete: :restrict
    add_foreign_key :workforce_branch_memberships, :permission_profile_revisions,
      column: [ :permission_profile_revision_id, :brand_id ], primary_key: [ :id, :brand_id ],
      name: "fk_workforce_memberships_profile_brand", on_delete: :restrict
    add_index :workforce_branch_memberships, [ :user_id, :branch_id ], unique: true,
      where: "status IN ('active', 'suspended')",
      name: "uq_workforce_branch_membership"
    add_index :workforce_branch_memberships, [ :user_id, :status ],
      name: "ix_workforce_memberships_user_status"
    add_check_constraint :workforce_branch_memberships,
      "status IN ('active', 'suspended', 'ended')",
      name: "workforce_branch_memberships_status"
    add_check_constraint :workforce_branch_memberships,
      "(status IN ('active', 'suspended') AND ended_at IS NULL) OR " \
        "(status = 'ended' AND ended_at IS NOT NULL)",
      name: "workforce_branch_memberships_lifecycle"

    change_table :authentication_sessions, bulk: true do |t|
      t.uuid :brand_id
      t.uuid :workforce_branch_membership_id
      t.integer :security_version, null: false, default: 1
    end
    execute <<~SQL
      UPDATE authentication_sessions AS sessions
      SET brand_id = users.brand_id,
          security_version = users.security_version
      FROM users
      WHERE users.id = sessions.user_id
    SQL
    add_foreign_key :authentication_sessions, :brands, on_delete: :restrict
    add_foreign_key :authentication_sessions, :workforce_branch_memberships,
      on_delete: :restrict
    add_check_constraint :authentication_sessions,
      "security_version > 0",
      name: "authentication_sessions_security_version_positive"
  end

  def down
    remove_check_constraint :authentication_sessions,
      name: "authentication_sessions_security_version_positive"
    remove_foreign_key :authentication_sessions, column: :workforce_branch_membership_id
    remove_foreign_key :authentication_sessions, column: :brand_id
    remove_columns :authentication_sessions,
      :brand_id, :workforce_branch_membership_id, :security_version

    drop_table :workforce_branch_memberships
    drop_table :report_permission_grants
    drop_table :permission_grants
    drop_table :permission_profile_revisions
    drop_table :permission_profiles

    remove_check_constraint :users, name: "users_security_version_positive"
    remove_check_constraint :users, name: "users_classification"
    remove_check_constraint :users, name: "users_account_identifier_format"
    remove_index :users, name: "uq_users_brand_account_identifier"
    remove_index :users, name: "uq_users_id_brand"
    remove_foreign_key :users, column: :brand_id
    change_column_null :users, :organization_id, false
    remove_columns :users, :brand_id, :account_name, :classification, :security_version

    remove_check_constraint :owner_authentication_sessions,
      name: "owner_session_authentication_evidence"
    remove_check_constraint :owner_authentication_sessions,
      name: "owner_session_authentication_method"
    remove_foreign_key :owner_authentication_sessions, column: :brand_id
    remove_foreign_key :owner_authentication_sessions, column: :owner_brand_assignment_id
    remove_columns :owner_authentication_sessions,
      :owner_brand_assignment_id, :brand_id, :authentication_method
    change_column_null :owner_authentication_sessions, :authenticated_credential_id, false

    drop_table :owner_brand_assignments
    remove_check_constraint :owner_identities, name: "owner_identities_owner_code_format"
    remove_index :owner_identities, name: "uq_owner_identities_owner_code"
    remove_columns :owner_identities, :owner_code, :password_digest, :password_changed_at

    change_column_null :branches, :organization_id, false
    change_column_null :brands, :organization_id, false
  end
end
