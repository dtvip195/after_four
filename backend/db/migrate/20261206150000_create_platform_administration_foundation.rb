class CreatePlatformAdministrationFoundation < ActiveRecord::Migration[8.1]
  ZERO_UUID = "00000000-0000-0000-0000-000000000000"
  DIRECTORY_STATUSES = %w[active suspended closed].freeze

  def up
    migrate_directory_hierarchy
    create_platform_root_security
    create_owner_identity_and_governance
    extend_workforce_role_assignment_approval
    create_workforce_invitations
    create_platform_support_access
    create_platform_administration_events
    install_history_guards
  end

  def down
    refuse_unsafe_rollback!

    remove_history_guards
    drop_table :platform_administration_events
    drop_table :platform_support_access_grants
    drop_table :workforce_access_invitations
    remove_foreign_key :owner_invitations, column: :membership_proposal_id
    drop_table :owner_membership_decisions
    drop_table :owner_membership_proposals
    drop_table :owner_governance_policies
    restore_workforce_role_assignment_approval
    drop_table :brand_owner_memberships
    drop_table :owner_webauthn_ceremonies
    drop_table :owner_invitations
    drop_table :owner_authentication_sessions
    drop_table :owner_webauthn_credentials
    drop_table :owner_identities
    drop_table :platform_root_recovery_approvals
    drop_table :platform_root_recovery_requests
    drop_table :platform_root_recovery_materials
    drop_table :platform_root_step_up_assurances
    drop_table :platform_root_webauthn_ceremonies
    drop_table :platform_root_authentication_sessions
    drop_table :platform_root_webauthn_credentials
    drop_table :platform_root_identities

    remove_foreign_key :branches, name: "fk_branches_canonical_organization_brand"
    remove_index :branches, name: "uq_branches_id_organization_brand"
    remove_index :branches, name: "ix_branches_organization"
    remove_check_constraint :branches, name: "branches_platform_status_allowed"
    remove_columns :branches, :organization_id, :platform_status, :platform_metadata

    remove_foreign_key :organizations, name: "fk_organizations_canonical_brand"
    remove_index :organizations, name: "uq_organizations_id_brand"
    remove_index :organizations, name: "ix_organizations_brand"
    remove_check_constraint :organizations, name: "organizations_platform_status_allowed"
    remove_columns :organizations, :brand_id, :platform_status, :platform_metadata

    remove_index :brands, name: "uq_brands_normalized_slug"
    remove_check_constraint :brands, name: "brands_platform_status_allowed"
    remove_check_constraint :brands, name: "brands_slug_format"
    remove_columns :brands, :slug, :platform_status, :platform_metadata

    remove_foreign_key :brands, name: "fk_brands_organization"
    add_foreign_key :brands, :organizations,
      column: :organization_id,
      name: "fk_brands_organization",
      on_delete: :restrict
  end

  private

  def migrate_directory_hierarchy
    ambiguous = select_value(<<~SQL)
      SELECT COUNT(*)
      FROM public.organizations AS organizations
      LEFT JOIN public.brands AS brands ON brands.organization_id = organizations.id
      GROUP BY organizations.id
      HAVING COUNT(brands.id) <> 1
      LIMIT 1
    SQL
    if ambiguous.present?
      raise ActiveRecord::MigrationError,
        "Platform Administration requires exactly one unambiguous legacy Brand for every existing Organization"
    end

    remove_foreign_key :brands, name: "fk_brands_organization"
    add_foreign_key :brands, :organizations,
      column: :organization_id,
      name: "fk_brands_organization",
      on_delete: :restrict,
      deferrable: :deferred

    add_column :brands, :slug, :string, limit: 100
    add_column :brands, :platform_status, :string, null: false, default: "active", limit: 24
    add_column :brands, :platform_metadata, :jsonb, null: false, default: {}
    execute <<~SQL
      UPDATE public.brands
      SET slug = lower(regexp_replace(regexp_replace(name, '[^[:alnum:]]+', '-', 'g'), '(^-|-$)', '', 'g'));

      UPDATE public.brands
      SET slug = 'brand-' || replace(id::text, '-', '')
      WHERE slug IS NULL OR slug = '';

      WITH duplicate_slugs AS (
        SELECT id,
          row_number() OVER (PARTITION BY slug ORDER BY created_at, id) AS occurrence
        FROM public.brands
      )
      UPDATE public.brands AS brands
      SET slug = left(brands.slug, 66) || '-' || replace(brands.id::text, '-', '')
      FROM duplicate_slugs
      WHERE duplicate_slugs.id = brands.id
        AND duplicate_slugs.occurrence > 1;
    SQL
    change_column_null :brands, :slug, false
    add_index :brands, "lower(slug)", unique: true, name: "uq_brands_normalized_slug"
    add_check_constraint :brands,
      "slug ~ '^[a-z0-9](?:[a-z0-9-]{0,98}[a-z0-9])?$'",
      name: "brands_slug_format"
    add_check_constraint :brands,
      "platform_status IN (#{DIRECTORY_STATUSES.map { |value| quote(value) }.join(', ')})",
      name: "brands_platform_status_allowed"

    add_column :organizations, :brand_id, :uuid
    add_column :organizations, :platform_status, :string, null: false, default: "active", limit: 24
    add_column :organizations, :platform_metadata, :jsonb, null: false, default: {}
    execute <<~SQL
      UPDATE public.organizations AS organizations
      SET brand_id = brands.id
      FROM public.brands AS brands
      WHERE brands.organization_id = organizations.id;
    SQL
    change_column_null :organizations, :brand_id, false
    add_index :organizations, :brand_id, name: "ix_organizations_brand"
    add_index :organizations, [ :id, :brand_id ], unique: true, name: "uq_organizations_id_brand"
    add_foreign_key :organizations, :brands,
      column: :brand_id,
      name: "fk_organizations_canonical_brand",
      on_delete: :restrict,
      deferrable: :deferred
    add_check_constraint :organizations,
      "platform_status IN (#{DIRECTORY_STATUSES.map { |value| quote(value) }.join(', ')})",
      name: "organizations_platform_status_allowed"

    add_column :branches, :organization_id, :uuid
    add_column :branches, :platform_status, :string, null: false, default: "active", limit: 24
    add_column :branches, :platform_metadata, :jsonb, null: false, default: {}
    execute <<~SQL
      UPDATE public.branches AS branches
      SET organization_id = organizations.id
      FROM public.organizations AS organizations
      WHERE organizations.brand_id = branches.brand_id;
    SQL
    change_column_null :branches, :organization_id, false
    add_index :branches, :organization_id, name: "ix_branches_organization"
    add_index :branches, [ :id, :organization_id, :brand_id ], unique: true,
      name: "uq_branches_id_organization_brand"
    add_foreign_key :branches, :organizations,
      column: [ :organization_id, :brand_id ],
      primary_key: [ :id, :brand_id ],
      name: "fk_branches_canonical_organization_brand",
      on_delete: :restrict
    add_check_constraint :branches,
      "platform_status IN (#{DIRECTORY_STATUSES.map { |value| quote(value) }.join(', ')})",
      name: "branches_platform_status_allowed"

    execute <<~SQL
      CREATE FUNCTION public.platform_validate_brand_anchor()
      RETURNS trigger
      LANGUAGE plpgsql
      SECURITY INVOKER
      SET search_path = pg_catalog, public
      AS $function$
      DECLARE
        v_brand_id uuid;
        v_organization_id uuid;
      BEGIN
        IF TG_TABLE_NAME = 'brands' THEN
          v_brand_id := NEW.id;
          v_organization_id := NEW.organization_id;
        ELSE
          SELECT brands.id, brands.organization_id
          INTO v_brand_id, v_organization_id
          FROM public.brands
          WHERE brands.organization_id = NEW.id;
          IF NOT FOUND THEN
            RETURN NEW;
          END IF;
        END IF;

        IF NOT EXISTS (
          SELECT 1
          FROM public.organizations
          WHERE organizations.id = v_organization_id
            AND organizations.brand_id = v_brand_id
        ) THEN
          RAISE EXCEPTION USING
            ERRCODE = '23514',
            MESSAGE = 'Brand compatibility anchor must be an Organization belonging to that Brand';
        END IF;
        RETURN NEW;
      END
      $function$;

      CREATE CONSTRAINT TRIGGER brands_validate_compatibility_anchor
      AFTER INSERT OR UPDATE OF organization_id ON public.brands
      DEFERRABLE INITIALLY DEFERRED
      FOR EACH ROW EXECUTE FUNCTION public.platform_validate_brand_anchor();

      CREATE CONSTRAINT TRIGGER organizations_validate_compatibility_anchor
      AFTER INSERT OR UPDATE OF brand_id ON public.organizations
      DEFERRABLE INITIALLY DEFERRED
      FOR EACH ROW EXECUTE FUNCTION public.platform_validate_brand_anchor();
    SQL
  end

  def create_platform_root_security
    create_table :platform_root_identities, id: :uuid do |t|
      t.integer :singleton_key, null: false, default: 1
      t.string :email, null: false, limit: 254
      t.string :display_name, null: false, limit: 120
      t.string :webauthn_user_handle, null: false, limit: 255
      t.string :status, null: false, default: "pending_bootstrap", limit: 32
      t.string :bootstrap_token_digest, limit: 64
      t.datetime :bootstrap_expires_at
      t.datetime :activated_at
      t.datetime :recovery_locked_at
      t.integer :security_version, null: false, default: 1
      t.integer :lock_version, null: false, default: 0
      t.timestamps
    end
    add_index :platform_root_identities, :singleton_key, unique: true,
      name: "uq_platform_root_singleton"
    add_index :platform_root_identities, :webauthn_user_handle, unique: true,
      name: "uq_platform_root_webauthn_handle"
    add_check_constraint :platform_root_identities, "singleton_key = 1",
      name: "platform_root_singleton_key"
    add_check_constraint :platform_root_identities,
      "status IN ('pending_bootstrap', 'active', 'recovery_locked', 'suspended')",
      name: "platform_root_status_allowed"
    add_check_constraint :platform_root_identities,
      "(bootstrap_token_digest IS NULL) = (bootstrap_expires_at IS NULL)",
      name: "platform_root_bootstrap_pair"
    add_check_constraint :platform_root_identities,
      "bootstrap_token_digest IS NULL OR bootstrap_token_digest ~ '^[0-9a-f]{64}$'",
      name: "platform_root_bootstrap_digest"
    add_check_constraint :platform_root_identities, "security_version > 0",
      name: "platform_root_security_version_positive"

    create_table :platform_root_webauthn_credentials, id: :uuid do |t|
      t.uuid :platform_root_identity_id, null: false
      t.string :credential_id, null: false, limit: 1024
      t.text :public_key, null: false
      t.bigint :sign_count, null: false, default: 0
      t.string :nickname, null: false, limit: 120
      t.string :authenticator_attachment, limit: 32
      t.jsonb :transports, null: false, default: []
      t.boolean :backup_eligible, null: false, default: false
      t.boolean :backed_up, null: false, default: false
      t.datetime :last_used_at
      t.datetime :revoked_at
      t.string :revocation_reason, limit: 160
      t.integer :lock_version, null: false, default: 0
      t.timestamps
    end
    add_foreign_key :platform_root_webauthn_credentials, :platform_root_identities,
      on_delete: :restrict
    add_index :platform_root_webauthn_credentials, :credential_id, unique: true,
      name: "uq_platform_root_webauthn_credential"
    add_check_constraint :platform_root_webauthn_credentials, "sign_count >= 0",
      name: "platform_root_credential_sign_count_nonnegative"
    add_check_constraint :platform_root_webauthn_credentials,
      "jsonb_typeof(transports) = 'array'",
      name: "platform_root_credential_transports_array"

    create_table :platform_root_authentication_sessions, id: :uuid do |t|
      t.uuid :platform_root_identity_id, null: false
      t.string :secret_verifier_digest, null: false, limit: 64
      t.string :csrf_verifier_digest, null: false, limit: 64
      t.uuid :authenticated_credential_id, null: false
      t.datetime :authenticated_at, null: false
      t.datetime :last_seen_at, null: false
      t.datetime :idle_expires_at, null: false
      t.datetime :absolute_expires_at, null: false
      t.datetime :revoked_at
      t.string :revocation_reason, limit: 160
      t.string :client_label, limit: 120
      t.integer :security_version, null: false
      t.integer :lock_version, null: false, default: 0
      t.timestamps
    end
    add_foreign_key :platform_root_authentication_sessions, :platform_root_identities,
      on_delete: :restrict
    add_foreign_key :platform_root_authentication_sessions,
      :platform_root_webauthn_credentials,
      column: :authenticated_credential_id,
      on_delete: :restrict,
      name: "fk_platform_root_sessions_credential"
    add_index :platform_root_authentication_sessions,
      [ :platform_root_identity_id, :revoked_at ],
      name: "ix_platform_root_sessions_active"
    add_check_constraint :platform_root_authentication_sessions,
      "secret_verifier_digest ~ '^[0-9a-f]{64}$' AND csrf_verifier_digest ~ '^[0-9a-f]{64}$'",
      name: "platform_root_session_digest_format"
    add_check_constraint :platform_root_authentication_sessions,
      "idle_expires_at <= absolute_expires_at",
      name: "platform_root_session_expiry_order"

    create_table :platform_root_webauthn_ceremonies, id: :uuid do |t|
      t.uuid :platform_root_identity_id, null: false
      t.uuid :session_id
      t.string :purpose, null: false, limit: 32
      t.string :action_code, limit: 120
      t.text :challenge, null: false
      t.string :policy_version, null: false, limit: 32
      t.datetime :expires_at, null: false
      t.datetime :consumed_at
      t.string :outcome, limit: 24
      t.timestamps
    end
    add_foreign_key :platform_root_webauthn_ceremonies, :platform_root_identities,
      on_delete: :restrict
    add_foreign_key :platform_root_webauthn_ceremonies,
      :platform_root_authentication_sessions,
      column: :session_id,
      on_delete: :restrict,
      name: "fk_platform_root_ceremonies_session"
    add_index :platform_root_webauthn_ceremonies, :expires_at
    add_check_constraint :platform_root_webauthn_ceremonies,
      "purpose IN ('bootstrap_registration', 'authentication', 'step_up', 'factor_registration', 'recovery_registration')",
      name: "platform_root_ceremony_purpose_allowed"
    add_check_constraint :platform_root_webauthn_ceremonies,
      "(purpose IN ('step_up', 'factor_registration')) = (session_id IS NOT NULL)",
      name: "platform_root_ceremony_session_scope"

    create_table :platform_root_step_up_assurances, id: :uuid do |t|
      t.uuid :platform_root_identity_id, null: false
      t.uuid :session_id, null: false
      t.uuid :credential_id, null: false
      t.string :action_code, null: false, limit: 120
      t.uuid :target_id
      t.datetime :verified_at, null: false
      t.datetime :expires_at, null: false
      t.datetime :invalidated_at
      t.string :policy_version, null: false, limit: 32
      t.timestamps
    end
    add_foreign_key :platform_root_step_up_assurances, :platform_root_identities,
      on_delete: :restrict
    add_foreign_key :platform_root_step_up_assurances,
      :platform_root_authentication_sessions,
      column: :session_id,
      on_delete: :restrict,
      name: "fk_platform_root_assurances_session"
    add_foreign_key :platform_root_step_up_assurances,
      :platform_root_webauthn_credentials,
      column: :credential_id,
      on_delete: :restrict,
      name: "fk_platform_root_assurances_credential"
    add_index :platform_root_step_up_assurances,
      [ :session_id, :action_code, :target_id, :expires_at ],
      name: "ix_platform_root_assurance_lookup"
    add_check_constraint :platform_root_step_up_assurances,
      "expires_at > verified_at",
      name: "platform_root_assurance_positive_window"

    create_table :platform_root_recovery_materials, id: :uuid do |t|
      t.uuid :platform_root_identity_id, null: false
      t.string :code_digest, null: false, limit: 64
      t.string :custodian_label, null: false, limit: 120
      t.string :status, null: false, default: "active", limit: 24
      t.datetime :consumed_at
      t.datetime :revoked_at
      t.timestamps
    end
    add_foreign_key :platform_root_recovery_materials, :platform_root_identities,
      on_delete: :restrict
    add_index :platform_root_recovery_materials, :code_digest, unique: true,
      name: "uq_platform_root_recovery_code_digest"
    add_check_constraint :platform_root_recovery_materials,
      "code_digest ~ '^[0-9a-f]{64}$'",
      name: "platform_root_recovery_digest_format"
    add_check_constraint :platform_root_recovery_materials,
      "status IN ('active', 'consumed', 'revoked')",
      name: "platform_root_recovery_material_status"

    create_table :platform_root_recovery_requests, id: :uuid do |t|
      t.uuid :platform_root_identity_id, null: false
      t.uuid :recovery_material_id, null: false
      t.string :status, null: false, default: "pending", limit: 24
      t.text :reason, null: false
      t.datetime :available_at, null: false
      t.datetime :completed_at
      t.datetime :cancelled_at
      t.string :enrollment_token_digest, limit: 64
      t.datetime :enrollment_token_expires_at
      t.timestamps
    end
    add_foreign_key :platform_root_recovery_requests, :platform_root_identities,
      on_delete: :restrict
    add_foreign_key :platform_root_recovery_requests, :platform_root_recovery_materials,
      column: :recovery_material_id,
      on_delete: :restrict
    add_check_constraint :platform_root_recovery_requests,
      "status IN ('pending', 'approved', 'ready', 'completed', 'cancelled', 'denied')",
      name: "platform_root_recovery_request_status"
    add_check_constraint :platform_root_recovery_requests,
      "(enrollment_token_digest IS NULL) = (enrollment_token_expires_at IS NULL)",
      name: "platform_root_recovery_enrollment_pair"

    create_table :platform_root_recovery_approvals, id: :uuid do |t|
      t.uuid :recovery_request_id, null: false
      t.string :custodian_label, null: false, limit: 120
      t.string :decision, null: false, limit: 16
      t.string :approval_reference_digest, null: false, limit: 64
      t.datetime :decided_at, null: false
      t.timestamps
    end
    add_foreign_key :platform_root_recovery_approvals, :platform_root_recovery_requests,
      column: :recovery_request_id,
      on_delete: :restrict
    add_index :platform_root_recovery_approvals,
      [ :recovery_request_id, :custodian_label ], unique: true,
      name: "uq_platform_root_recovery_custodian"
    add_check_constraint :platform_root_recovery_approvals,
      "decision IN ('approve', 'deny')",
      name: "platform_root_recovery_approval_decision"
    add_check_constraint :platform_root_recovery_approvals,
      "approval_reference_digest ~ '^[0-9a-f]{64}$'",
      name: "platform_root_recovery_approval_digest"
  end

  def create_owner_identity_and_governance
    create_table :owner_identities, id: :uuid do |t|
      t.string :email, null: false, limit: 254
      t.string :display_name, null: false, limit: 120
      t.string :webauthn_user_handle, null: false, limit: 255
      t.string :status, null: false, default: "invited", limit: 24
      t.datetime :activated_at
      t.datetime :suspended_at
      t.datetime :revoked_at
      t.integer :security_version, null: false, default: 1
      t.integer :lock_version, null: false, default: 0
      t.timestamps
    end
    add_index :owner_identities, "lower(email)", unique: true,
      name: "uq_owner_identities_normalized_email"
    add_index :owner_identities, :webauthn_user_handle, unique: true,
      name: "uq_owner_identities_webauthn_handle"
    add_check_constraint :owner_identities,
      "status IN ('invited', 'active', 'suspended', 'revoked')",
      name: "owner_identities_status_allowed"
    add_check_constraint :owner_identities, "security_version > 0",
      name: "owner_identities_security_version_positive"

    create_table :owner_webauthn_credentials, id: :uuid do |t|
      t.uuid :owner_identity_id, null: false
      t.string :credential_id, null: false, limit: 1024
      t.text :public_key, null: false
      t.bigint :sign_count, null: false, default: 0
      t.string :nickname, null: false, limit: 120
      t.string :authenticator_attachment, limit: 32
      t.jsonb :transports, null: false, default: []
      t.boolean :backup_eligible, null: false, default: false
      t.boolean :backed_up, null: false, default: false
      t.datetime :last_used_at
      t.datetime :revoked_at
      t.string :revocation_reason, limit: 160
      t.integer :lock_version, null: false, default: 0
      t.timestamps
    end
    add_foreign_key :owner_webauthn_credentials, :owner_identities, on_delete: :restrict
    add_index :owner_webauthn_credentials, :credential_id, unique: true,
      name: "uq_owner_webauthn_credential"
    add_check_constraint :owner_webauthn_credentials, "sign_count >= 0",
      name: "owner_credential_sign_count_nonnegative"

    create_table :owner_authentication_sessions, id: :uuid do |t|
      t.uuid :owner_identity_id, null: false
      t.uuid :authenticated_credential_id, null: false
      t.string :secret_verifier_digest, null: false, limit: 64
      t.string :csrf_verifier_digest, null: false, limit: 64
      t.datetime :authenticated_at, null: false
      t.datetime :last_seen_at, null: false
      t.datetime :idle_expires_at, null: false
      t.datetime :absolute_expires_at, null: false
      t.datetime :revoked_at
      t.string :revocation_reason, limit: 160
      t.integer :security_version, null: false
      t.integer :lock_version, null: false, default: 0
      t.timestamps
    end
    add_foreign_key :owner_authentication_sessions, :owner_identities, on_delete: :restrict
    add_foreign_key :owner_authentication_sessions, :owner_webauthn_credentials,
      column: :authenticated_credential_id,
      name: "fk_owner_sessions_credential",
      on_delete: :restrict
    add_index :owner_authentication_sessions, [ :owner_identity_id, :revoked_at ],
      name: "ix_owner_sessions_active"
    add_check_constraint :owner_authentication_sessions,
      "secret_verifier_digest ~ '^[0-9a-f]{64}$' AND csrf_verifier_digest ~ '^[0-9a-f]{64}$'",
      name: "owner_session_digest_format"
    add_check_constraint :owner_authentication_sessions,
      "idle_expires_at <= absolute_expires_at",
      name: "owner_session_expiry_order"

    create_table :owner_webauthn_ceremonies, id: :uuid do |t|
      t.uuid :owner_identity_id, null: false
      t.uuid :owner_invitation_id
      t.uuid :session_id
      t.string :purpose, null: false, limit: 32
      t.string :action_code, limit: 120
      t.text :challenge, null: false
      t.datetime :expires_at, null: false
      t.datetime :consumed_at
      t.string :outcome, limit: 24
      t.timestamps
    end
    add_foreign_key :owner_webauthn_ceremonies, :owner_identities, on_delete: :restrict
    add_foreign_key :owner_webauthn_ceremonies, :owner_authentication_sessions,
      column: :session_id,
      name: "fk_owner_ceremonies_session",
      on_delete: :restrict
    add_index :owner_webauthn_ceremonies, :expires_at
    add_check_constraint :owner_webauthn_ceremonies,
      "purpose IN ('invitation_registration', 'authentication', 'step_up', 'factor_registration')",
      name: "owner_ceremony_purpose_allowed"

    create_table :owner_invitations, id: :uuid do |t|
      t.uuid :brand_id, null: false
      t.uuid :owner_identity_id, null: false
      t.string :email, null: false, limit: 254
      t.string :token_digest, null: false, limit: 64
      t.string :status, null: false, default: "pending", limit: 24
      t.string :invited_by_type, null: false, limit: 24
      t.uuid :invited_by_id, null: false
      t.uuid :membership_proposal_id
      t.datetime :expires_at, null: false
      t.datetime :accepted_at
      t.datetime :revoked_at
      t.timestamps
    end
    add_foreign_key :owner_invitations, :brands, on_delete: :restrict
    add_foreign_key :owner_invitations, :owner_identities, on_delete: :restrict
    add_index :owner_invitations, :token_digest, unique: true,
      name: "uq_owner_invitations_token_digest"
    add_index :owner_invitations, [ :brand_id, :owner_identity_id, :status ],
      name: "ix_owner_invitations_membership"
    add_check_constraint :owner_invitations,
      "token_digest ~ '^[0-9a-f]{64}$'",
      name: "owner_invitations_token_digest_format"
    add_check_constraint :owner_invitations,
      "status IN ('pending', 'accepted', 'expired', 'revoked')",
      name: "owner_invitations_status_allowed"
    add_check_constraint :owner_invitations,
      "invited_by_type IN ('platform_root', 'brand_owner')",
      name: "owner_invitations_actor_type"

    create_table :brand_owner_memberships, id: :uuid do |t|
      t.uuid :brand_id, null: false
      t.uuid :owner_identity_id, null: false
      t.uuid :owner_invitation_id
      t.uuid :predecessor_membership_id
      t.string :status, null: false, default: "invited", limit: 24
      t.integer :generation, null: false, default: 1
      t.datetime :effective_from
      t.datetime :ended_at
      t.string :end_reason, limit: 160
      t.string :governance_policy_version, null: false, limit: 32
      t.string :transition_actor_type, null: false, limit: 24
      t.uuid :transition_actor_id, null: false
      t.integer :lock_version, null: false, default: 0
      t.timestamps
    end
    add_foreign_key :brand_owner_memberships, :brands, on_delete: :restrict
    add_foreign_key :brand_owner_memberships, :owner_identities, on_delete: :restrict
    add_foreign_key :brand_owner_memberships, :owner_invitations, on_delete: :restrict
    add_foreign_key :brand_owner_memberships, :brand_owner_memberships,
      column: :predecessor_membership_id,
      name: "fk_brand_owner_memberships_predecessor",
      on_delete: :restrict
    add_index :brand_owner_memberships,
      [ :brand_id, :owner_identity_id, :generation ], unique: true,
      name: "uq_brand_owner_membership_generation"
    add_index :brand_owner_memberships,
      [ :brand_id, :owner_identity_id ], unique: true,
      where: "status IN ('invited', 'active', 'suspended')",
      name: "uq_brand_owner_current_membership"
    add_index :brand_owner_memberships, [ :brand_id, :status ],
      name: "ix_brand_owner_memberships_status"
    add_check_constraint :brand_owner_memberships,
      "status IN ('invited', 'active', 'suspended', 'departed', 'revoked')",
      name: "brand_owner_memberships_status_allowed"
    add_check_constraint :brand_owner_memberships,
      "transition_actor_type IN ('platform_root', 'brand_owner', 'system')",
      name: "brand_owner_memberships_actor_type"
    add_check_constraint :brand_owner_memberships, "generation > 0",
      name: "brand_owner_memberships_generation_positive"
    add_check_constraint :brand_owner_memberships,
      "(status = 'invited' AND effective_from IS NULL AND ended_at IS NULL) OR " \
      "(status IN ('active', 'suspended') AND effective_from IS NOT NULL AND ended_at IS NULL) OR " \
      "(status IN ('departed', 'revoked') AND effective_from IS NOT NULL AND ended_at IS NOT NULL)",
      name: "brand_owner_memberships_lifecycle_interval"
    add_check_constraint :brand_owner_memberships,
      "ended_at IS NULL OR effective_from IS NULL OR ended_at >= effective_from",
      name: "brand_owner_memberships_end_after_start"

    add_foreign_key :owner_webauthn_ceremonies, :owner_invitations,
      on_delete: :restrict

    create_table :owner_governance_policies, id: :uuid do |t|
      t.string :version, null: false, limit: 32
      t.string :status, null: false, default: "provisional", limit: 24
      t.string :addition_rule, null: false, limit: 48
      t.string :removal_rule, null: false, limit: 48
      t.boolean :root_countersign_removal, null: false, default: true
      t.boolean :protect_final_active_owner, null: false, default: true
      t.datetime :effective_from, null: false
      t.datetime :retired_at
      t.timestamps
    end
    add_index :owner_governance_policies, :version, unique: true,
      name: "uq_owner_governance_policy_version"
    add_index :owner_governance_policies, :status, unique: true,
      where: "status = 'provisional'",
      name: "uq_owner_governance_current_provisional"
    add_check_constraint :owner_governance_policies,
      "status IN ('provisional', 'approved', 'retired')",
      name: "owner_governance_policy_status"

    create_table :owner_membership_proposals, id: :uuid do |t|
      t.uuid :brand_id, null: false
      t.uuid :target_owner_identity_id, null: false
      t.uuid :target_membership_id
      t.string :action, null: false, limit: 24
      t.string :status, null: false, default: "pending", limit: 24
      t.uuid :governance_policy_id, null: false
      t.jsonb :eligible_membership_ids, null: false, default: []
      t.string :proposed_by_type, null: false, limit: 24
      t.uuid :proposed_by_id, null: false
      t.text :reason, null: false
      t.boolean :root_countersign_required, null: false, default: false
      t.datetime :expires_at, null: false
      t.datetime :resolved_at
      t.timestamps
    end
    add_foreign_key :owner_membership_proposals, :brands, on_delete: :restrict
    add_foreign_key :owner_membership_proposals, :owner_identities,
      column: :target_owner_identity_id,
      name: "fk_owner_proposals_target_identity",
      on_delete: :restrict
    add_foreign_key :owner_membership_proposals, :brand_owner_memberships,
      column: :target_membership_id,
      name: "fk_owner_proposals_target_membership",
      on_delete: :restrict
    add_foreign_key :owner_membership_proposals, :owner_governance_policies,
      column: :governance_policy_id,
      on_delete: :restrict
    add_index :owner_membership_proposals, [ :brand_id, :status ],
      name: "ix_owner_membership_proposals_status"
    add_check_constraint :owner_membership_proposals,
      "action IN ('add', 'suspend', 'remove')",
      name: "owner_membership_proposals_action"
    add_check_constraint :owner_membership_proposals,
      "status IN ('pending', 'approved', 'rejected', 'expired', 'cancelled')",
      name: "owner_membership_proposals_status"
    add_check_constraint :owner_membership_proposals,
      "proposed_by_type IN ('platform_root', 'brand_owner')",
      name: "owner_membership_proposals_actor_type"
    add_check_constraint :owner_membership_proposals,
      "jsonb_typeof(eligible_membership_ids) = 'array'",
      name: "owner_membership_proposals_eligible_array"

    create_table :owner_membership_decisions, id: :uuid do |t|
      t.uuid :proposal_id, null: false
      t.string :decider_type, null: false, limit: 24
      t.uuid :decider_id, null: false
      t.uuid :decider_membership_id
      t.string :decision, null: false, limit: 16
      t.text :reason, null: false
      t.datetime :decided_at, null: false
      t.timestamps
    end
    add_foreign_key :owner_membership_decisions, :owner_membership_proposals,
      column: :proposal_id,
      on_delete: :restrict
    add_foreign_key :owner_membership_decisions, :brand_owner_memberships,
      column: :decider_membership_id,
      on_delete: :restrict
    add_index :owner_membership_decisions,
      [ :proposal_id, :decider_type, :decider_id ], unique: true,
      name: "uq_owner_membership_decision_actor"
    add_check_constraint :owner_membership_decisions,
      "decider_type IN ('platform_root', 'brand_owner')",
      name: "owner_membership_decisions_actor_type"
    add_check_constraint :owner_membership_decisions,
      "decision IN ('approve', 'reject')",
      name: "owner_membership_decisions_decision"

    add_foreign_key :owner_invitations, :owner_membership_proposals,
      column: :membership_proposal_id,
      on_delete: :restrict

    execute <<~SQL
      INSERT INTO public.owner_governance_policies (
        id, version, status, addition_rule, removal_rule,
        root_countersign_removal, protect_final_active_owner,
        effective_from, created_at, updated_at
      ) VALUES (
        gen_random_uuid(), 'provisional-v1', 'provisional',
        'unanimous_active_owners', 'unanimous_non_target_owners',
        TRUE, TRUE, statement_timestamp(), statement_timestamp(), statement_timestamp()
      );
    SQL
  end

  def create_workforce_invitations
    create_table :workforce_access_invitations, id: :uuid do |t|
      t.uuid :brand_id, null: false
      t.uuid :organization_id, null: false
      t.uuid :branch_id, null: false
      t.uuid :invited_by_membership_id, null: false
      t.string :role_code, null: false, limit: 32
      t.string :email, null: false, limit: 254
      t.string :username, null: false, limit: 100
      t.string :token_digest, null: false, limit: 64
      t.string :status, null: false, default: "pending", limit: 24
      t.datetime :expires_at, null: false
      t.datetime :accepted_at
      t.datetime :revoked_at
      t.uuid :created_user_id
      t.uuid :created_role_assignment_id
      t.timestamps
    end
    add_foreign_key :workforce_access_invitations, :brands, on_delete: :restrict
    add_foreign_key :workforce_access_invitations, :organizations,
      column: [ :organization_id, :brand_id ],
      primary_key: [ :id, :brand_id ],
      name: "fk_workforce_invitations_organization_brand",
      on_delete: :restrict
    add_foreign_key :workforce_access_invitations, :branches,
      column: [ :branch_id, :organization_id, :brand_id ],
      primary_key: [ :id, :organization_id, :brand_id ],
      name: "fk_workforce_invitations_branch_scope",
      on_delete: :restrict
    add_foreign_key :workforce_access_invitations, :brand_owner_memberships,
      column: :invited_by_membership_id,
      on_delete: :restrict
    add_foreign_key :workforce_access_invitations, :users,
      column: :created_user_id,
      on_delete: :restrict
    add_foreign_key :workforce_access_invitations, :role_assignments,
      column: :created_role_assignment_id,
      on_delete: :restrict
    add_index :workforce_access_invitations, :token_digest, unique: true,
      name: "uq_workforce_invitations_token_digest"
    add_index :workforce_access_invitations, [ :organization_id, :status ],
      name: "ix_workforce_invitations_status"
    add_check_constraint :workforce_access_invitations,
      "role_code IN ('branch_manager', 'staff')",
      name: "workforce_invitations_role_allowed"
    add_check_constraint :workforce_access_invitations,
      "status IN ('pending', 'accepted', 'expired', 'revoked')",
      name: "workforce_invitations_status_allowed"
    add_check_constraint :workforce_access_invitations,
      "token_digest ~ '^[0-9a-f]{64}$'",
      name: "workforce_invitations_token_digest_format"
  end

  def extend_workforce_role_assignment_approval
    remove_foreign_key :employee_branch_assignments,
      name: "fk_employee_branch_assignments_brand_organization"
    add_foreign_key :employee_branch_assignments, :organizations,
      column: [ :organization_id, :brand_id ],
      primary_key: [ :id, :brand_id ],
      name: "fk_employee_branch_assignments_canonical_organization_brand",
      on_delete: :restrict

    remove_foreign_key :role_assignments,
      name: "fk_role_assignments_brand_organization"
    add_foreign_key :role_assignments, :organizations,
      column: [ :organization_id, :brand_id ],
      primary_key: [ :id, :brand_id ],
      name: "fk_role_assignments_canonical_organization_brand",
      on_delete: :restrict

    change_column_null :role_assignments, :approved_by_user_id, true
    add_column :role_assignments, :approved_by_owner_membership_id, :uuid
    add_column :role_assignments, :terminated_by_owner_membership_id, :uuid
    add_foreign_key :role_assignments, :brand_owner_memberships,
      column: :approved_by_owner_membership_id,
      name: "fk_role_assignments_owner_approver",
      on_delete: :restrict
    add_foreign_key :role_assignments, :brand_owner_memberships,
      column: :terminated_by_owner_membership_id,
      name: "fk_role_assignments_owner_terminator",
      on_delete: :restrict

    remove_check_constraint :role_assignments, name: "role_assignments_no_self_approval"
    remove_check_constraint :role_assignments, name: "role_assignments_termination_triplet"
    add_check_constraint :role_assignments,
      "num_nonnulls(approved_by_user_id, approved_by_owner_membership_id) = 1",
      name: "role_assignments_exactly_one_approver"
    add_check_constraint :role_assignments,
      "approved_by_user_id IS NULL OR approved_by_user_id <> user_id",
      name: "role_assignments_no_self_approval"
    add_check_constraint :role_assignments,
      "((terminated_at IS NULL) = (termination_approval_reference IS NULL)) AND " \
      "((terminated_at IS NULL AND num_nonnulls(terminated_by_user_id, " \
      "terminated_by_owner_membership_id) = 0) OR " \
      "(terminated_at IS NOT NULL AND num_nonnulls(terminated_by_user_id, " \
      "terminated_by_owner_membership_id) = 1))",
      name: "role_assignments_termination_actor_evidence"

    change_column_null :user_employee_links, :approved_by_user_id, true
    add_column :user_employee_links, :approved_by_owner_membership_id, :uuid
    add_column :user_employee_links, :terminated_by_owner_membership_id, :uuid
    add_foreign_key :user_employee_links, :brand_owner_memberships,
      column: :approved_by_owner_membership_id,
      name: "fk_user_employee_links_owner_approver",
      on_delete: :restrict
    add_foreign_key :user_employee_links, :brand_owner_memberships,
      column: :terminated_by_owner_membership_id,
      name: "fk_user_employee_links_owner_terminator",
      on_delete: :restrict
    remove_check_constraint :user_employee_links, name: "user_employee_links_no_self_approval"
    remove_check_constraint :user_employee_links, name: "user_employee_links_termination_triplet"
    add_check_constraint :user_employee_links,
      "num_nonnulls(approved_by_user_id, approved_by_owner_membership_id) = 1",
      name: "user_employee_links_exactly_one_approver"
    add_check_constraint :user_employee_links,
      "approved_by_user_id IS NULL OR approved_by_user_id <> user_id",
      name: "user_employee_links_no_self_approval"
    add_check_constraint :user_employee_links,
      "((terminated_at IS NULL) = (termination_approval_reference IS NULL)) AND " \
      "((terminated_at IS NULL AND num_nonnulls(terminated_by_user_id, " \
      "terminated_by_owner_membership_id) = 0) OR " \
      "(terminated_at IS NOT NULL AND num_nonnulls(terminated_by_user_id, " \
      "terminated_by_owner_membership_id) = 1))",
      name: "user_employee_links_termination_actor_evidence"

    extend_workforce_history_protection
  end

  def restore_workforce_role_assignment_approval
    if select_value(<<~SQL).to_i.positive?
      SELECT COUNT(*)
      FROM public.role_assignments
      WHERE approved_by_owner_membership_id IS NOT NULL
        OR terminated_by_owner_membership_id IS NOT NULL
    SQL
      raise ActiveRecord::MigrationError,
        "Cannot remove Brand Owner approval evidence while referenced Role Assignments exist"
    end

    if select_value(<<~SQL).to_i.positive?
      SELECT COUNT(*)
      FROM public.user_employee_links
      WHERE approved_by_owner_membership_id IS NOT NULL
        OR terminated_by_owner_membership_id IS NOT NULL
    SQL
      raise ActiveRecord::MigrationError,
        "Cannot remove Brand Owner approval evidence while referenced User Employee Links exist"
    end

    remove_check_constraint :user_employee_links,
      name: "user_employee_links_termination_actor_evidence"
    remove_check_constraint :user_employee_links, name: "user_employee_links_no_self_approval"
    remove_check_constraint :user_employee_links,
      name: "user_employee_links_exactly_one_approver"
    remove_foreign_key :user_employee_links, name: "fk_user_employee_links_owner_terminator"
    remove_foreign_key :user_employee_links, name: "fk_user_employee_links_owner_approver"
    remove_columns :user_employee_links, :terminated_by_owner_membership_id,
      :approved_by_owner_membership_id
    change_column_null :user_employee_links, :approved_by_user_id, false
    add_check_constraint :user_employee_links,
      "approved_by_user_id <> user_id",
      name: "user_employee_links_no_self_approval"
    add_check_constraint :user_employee_links,
      "(terminated_at IS NULL) = (termination_approval_reference IS NULL) AND " \
      "(terminated_at IS NULL) = (terminated_by_user_id IS NULL)",
      name: "user_employee_links_termination_triplet"

    remove_check_constraint :role_assignments, name: "role_assignments_termination_actor_evidence"
    remove_check_constraint :role_assignments, name: "role_assignments_no_self_approval"
    remove_check_constraint :role_assignments, name: "role_assignments_exactly_one_approver"
    remove_foreign_key :role_assignments, name: "fk_role_assignments_owner_terminator"
    remove_foreign_key :role_assignments, name: "fk_role_assignments_owner_approver"
    remove_columns :role_assignments, :terminated_by_owner_membership_id,
      :approved_by_owner_membership_id
    change_column_null :role_assignments, :approved_by_user_id, false
    add_check_constraint :role_assignments,
      "approved_by_user_id <> user_id",
      name: "role_assignments_no_self_approval"
    add_check_constraint :role_assignments,
      "(terminated_at IS NULL) = (termination_approval_reference IS NULL) AND " \
      "(terminated_at IS NULL) = (terminated_by_user_id IS NULL)",
      name: "role_assignments_termination_triplet"

    remove_foreign_key :employee_branch_assignments,
      name: "fk_employee_branch_assignments_canonical_organization_brand"
    add_foreign_key :employee_branch_assignments, :brands,
      column: [ :brand_id, :organization_id ],
      primary_key: [ :id, :organization_id ],
      name: "fk_employee_branch_assignments_brand_organization",
      on_delete: :restrict

    remove_foreign_key :role_assignments,
      name: "fk_role_assignments_canonical_organization_brand"
    add_foreign_key :role_assignments, :brands,
      column: [ :brand_id, :organization_id ],
      primary_key: [ :id, :organization_id ],
      name: "fk_role_assignments_brand_organization",
      on_delete: :restrict

    restore_workforce_history_protection
  end

  def extend_workforce_history_protection
    execute <<~SQL
      CREATE OR REPLACE FUNCTION public.identity_protect_role_assignment()
      RETURNS trigger
      LANGUAGE plpgsql
      SECURITY INVOKER
      SET search_path = pg_catalog, public
      AS $function$
      BEGIN
        IF TG_OP = 'DELETE' THEN
          RAISE EXCEPTION USING ERRCODE = 'IAR01', MESSAGE = 'role assignment history cannot be deleted';
        END IF;
        IF TG_OP = 'UPDATE' THEN
          IF ROW(NEW.id, NEW.user_id, NEW.organization_id, NEW.brand_id, NEW.branch_id,
                 NEW.role_code, NEW.effective_from, NEW.effective_until,
                 NEW.owner_approval_reference, NEW.approved_by_user_id,
                 NEW.approved_by_owner_membership_id, NEW.created_at)
             IS DISTINCT FROM
             ROW(OLD.id, OLD.user_id, OLD.organization_id, OLD.brand_id, OLD.branch_id,
                 OLD.role_code, OLD.effective_from, OLD.effective_until,
                 OLD.owner_approval_reference, OLD.approved_by_user_id,
                 OLD.approved_by_owner_membership_id, OLD.created_at)
             OR OLD.terminated_at IS NOT NULL
             OR NEW.terminated_at IS NULL
             OR NEW.termination_approval_reference IS NULL
             OR num_nonnulls(NEW.terminated_by_user_id,
                              NEW.terminated_by_owner_membership_id) <> 1
             OR NEW.lock_version <> OLD.lock_version + 1
             OR NEW.updated_at <= OLD.updated_at THEN
            RAISE EXCEPTION USING ERRCODE = 'IAR02', MESSAGE = 'invalid role assignment lifecycle transition';
          END IF;
        END IF;
        RETURN NEW;
      END
      $function$;

      CREATE OR REPLACE FUNCTION public.identity_protect_user_employee_link()
      RETURNS trigger
      LANGUAGE plpgsql
      SECURITY INVOKER
      SET search_path = pg_catalog, public
      AS $function$
      BEGIN
        IF TG_OP = 'DELETE' THEN
          RAISE EXCEPTION USING ERRCODE = 'IUL01', MESSAGE = 'user employee link history cannot be deleted';
        END IF;
        IF TG_OP = 'UPDATE' THEN
          IF ROW(NEW.id, NEW.user_id, NEW.employee_id, NEW.organization_id,
                 NEW.effective_from, NEW.effective_until,
                 NEW.owner_approval_reference, NEW.approved_by_user_id,
                 NEW.approved_by_owner_membership_id, NEW.created_at)
             IS DISTINCT FROM
             ROW(OLD.id, OLD.user_id, OLD.employee_id, OLD.organization_id,
                 OLD.effective_from, OLD.effective_until,
                 OLD.owner_approval_reference, OLD.approved_by_user_id,
                 OLD.approved_by_owner_membership_id, OLD.created_at)
             OR OLD.terminated_at IS NOT NULL
             OR NEW.terminated_at IS NULL
             OR NEW.termination_approval_reference IS NULL
             OR num_nonnulls(NEW.terminated_by_user_id,
                              NEW.terminated_by_owner_membership_id) <> 1
             OR NEW.lock_version <> OLD.lock_version + 1
             OR NEW.updated_at <= OLD.updated_at THEN
            RAISE EXCEPTION USING ERRCODE = 'IUL02', MESSAGE = 'invalid user employee link lifecycle transition';
          END IF;
        END IF;
        RETURN NEW;
      END
      $function$;
    SQL
  end

  def restore_workforce_history_protection
    execute <<~SQL
      CREATE OR REPLACE FUNCTION public.identity_protect_role_assignment()
      RETURNS trigger
      LANGUAGE plpgsql
      SECURITY INVOKER
      SET search_path = pg_catalog, public
      AS $function$
      BEGIN
        IF TG_OP = 'DELETE' THEN
          RAISE EXCEPTION USING ERRCODE = 'IAR01', MESSAGE = 'role assignment history cannot be deleted';
        END IF;
        IF TG_OP = 'UPDATE' THEN
          IF ROW(NEW.id, NEW.user_id, NEW.organization_id, NEW.brand_id, NEW.branch_id,
                 NEW.role_code, NEW.effective_from, NEW.effective_until,
                 NEW.owner_approval_reference, NEW.approved_by_user_id, NEW.created_at)
             IS DISTINCT FROM
             ROW(OLD.id, OLD.user_id, OLD.organization_id, OLD.brand_id, OLD.branch_id,
                 OLD.role_code, OLD.effective_from, OLD.effective_until,
                 OLD.owner_approval_reference, OLD.approved_by_user_id, OLD.created_at)
             OR OLD.terminated_at IS NOT NULL
             OR NEW.terminated_at IS NULL
             OR NEW.termination_approval_reference IS NULL
             OR NEW.terminated_by_user_id IS NULL
             OR NEW.lock_version <> OLD.lock_version + 1
             OR NEW.updated_at <= OLD.updated_at THEN
            RAISE EXCEPTION USING ERRCODE = 'IAR02', MESSAGE = 'invalid role assignment lifecycle transition';
          END IF;
        END IF;
        RETURN NEW;
      END
      $function$;

      CREATE OR REPLACE FUNCTION public.identity_protect_user_employee_link()
      RETURNS trigger
      LANGUAGE plpgsql
      SECURITY INVOKER
      SET search_path = pg_catalog, public
      AS $function$
      BEGIN
        IF TG_OP = 'DELETE' THEN
          RAISE EXCEPTION USING ERRCODE = 'IUL01', MESSAGE = 'user employee link history cannot be deleted';
        END IF;
        IF TG_OP = 'UPDATE' THEN
          IF ROW(NEW.id, NEW.user_id, NEW.employee_id, NEW.organization_id,
                 NEW.effective_from, NEW.effective_until,
                 NEW.owner_approval_reference, NEW.approved_by_user_id, NEW.created_at)
             IS DISTINCT FROM
             ROW(OLD.id, OLD.user_id, OLD.employee_id, OLD.organization_id,
                 OLD.effective_from, OLD.effective_until,
                 OLD.owner_approval_reference, OLD.approved_by_user_id, OLD.created_at)
             OR OLD.terminated_at IS NOT NULL
             OR NEW.terminated_at IS NULL
             OR NEW.termination_approval_reference IS NULL
             OR NEW.terminated_by_user_id IS NULL
             OR NEW.lock_version <> OLD.lock_version + 1
             OR NEW.updated_at <= OLD.updated_at THEN
            RAISE EXCEPTION USING ERRCODE = 'IUL02', MESSAGE = 'invalid user employee link lifecycle transition';
          END IF;
        END IF;
        RETURN NEW;
      END
      $function$;
    SQL
  end

  def create_platform_support_access
    create_table :platform_support_access_grants, id: :uuid do |t|
      t.uuid :brand_id, null: false
      t.uuid :requested_by_root_id, null: false
      t.uuid :approved_by_membership_id
      t.string :status, null: false, default: "requested", limit: 24
      t.text :business_justification, null: false
      t.jsonb :scope, null: false, default: {}
      t.boolean :read_only, null: false, default: true
      t.datetime :starts_at, null: false
      t.datetime :expires_at, null: false
      t.datetime :approved_at
      t.datetime :activated_at
      t.datetime :revoked_at
      t.string :revocation_reason, limit: 160
      t.integer :lock_version, null: false, default: 0
      t.timestamps
    end
    add_foreign_key :platform_support_access_grants, :brands, on_delete: :restrict
    add_foreign_key :platform_support_access_grants, :platform_root_identities,
      column: :requested_by_root_id,
      on_delete: :restrict
    add_foreign_key :platform_support_access_grants, :brand_owner_memberships,
      column: :approved_by_membership_id,
      on_delete: :restrict
    add_index :platform_support_access_grants, [ :brand_id, :status, :expires_at ],
      name: "ix_platform_support_access_status"
    add_check_constraint :platform_support_access_grants,
      "status IN ('requested', 'approved', 'active', 'expired', 'revoked', 'denied')",
      name: "platform_support_access_status_allowed"
    add_check_constraint :platform_support_access_grants,
      "expires_at > starts_at",
      name: "platform_support_access_positive_window"
    add_check_constraint :platform_support_access_grants,
      "jsonb_typeof(scope) = 'object'",
      name: "platform_support_access_scope_object"
  end

  def create_platform_administration_events
    create_table :platform_administration_events, id: :uuid do |t|
      t.string :actor_type, null: false, limit: 24
      t.uuid :actor_id
      t.uuid :session_id
      t.string :action, null: false, limit: 120
      t.string :target_type, limit: 80
      t.uuid :target_id
      t.string :outcome, null: false, limit: 24
      t.uuid :correlation_id, null: false
      t.string :policy_version, limit: 32
      t.jsonb :metadata, null: false, default: {}
      t.datetime :occurred_at, null: false
      t.datetime :recorded_at, null: false, default: -> { "statement_timestamp()" }
    end
    add_index :platform_administration_events, [ :occurred_at, :id ],
      name: "ix_platform_administration_events_time"
    add_index :platform_administration_events, [ :action, :occurred_at ],
      name: "ix_platform_administration_events_action"
    add_index :platform_administration_events, :correlation_id
    add_check_constraint :platform_administration_events,
      "actor_type IN ('platform_root', 'brand_owner', 'system', 'anonymous')",
      name: "platform_administration_events_actor_type"
    add_check_constraint :platform_administration_events,
      "(actor_type IN ('system', 'anonymous')) = (actor_id IS NULL)",
      name: "platform_administration_events_actor_shape"
    add_check_constraint :platform_administration_events,
      "(target_type IS NULL) = (target_id IS NULL)",
      name: "platform_administration_events_target_pair"
    add_check_constraint :platform_administration_events,
      "action ~ '^[a-z][a-z0-9_.:-]{2,119}$'",
      name: "platform_administration_events_action_format"
    add_check_constraint :platform_administration_events,
      "outcome IN ('succeeded', 'denied', 'failed', 'requested', 'approved', 'revoked')",
      name: "platform_administration_events_outcome"
    add_check_constraint :platform_administration_events,
      "jsonb_typeof(metadata) = 'object'",
      name: "platform_administration_events_metadata_object"
  end

  def install_history_guards
    execute <<~SQL
      CREATE FUNCTION public.platform_protect_immutable_history()
      RETURNS trigger
      LANGUAGE plpgsql
      SECURITY INVOKER
      SET search_path = pg_catalog, public
      AS $function$
      BEGIN
        RAISE EXCEPTION USING
          ERRCODE = 'P0001',
          MESSAGE = TG_TABLE_NAME || ' is append-only';
      END
      $function$;

      CREATE TRIGGER platform_administration_events_immutable
      BEFORE UPDATE OR DELETE ON public.platform_administration_events
      FOR EACH ROW EXECUTE FUNCTION public.platform_protect_immutable_history();

      CREATE TRIGGER platform_administration_events_reject_truncate
      BEFORE TRUNCATE ON public.platform_administration_events
      FOR EACH STATEMENT EXECUTE FUNCTION public.platform_protect_immutable_history();

      CREATE TRIGGER owner_membership_decisions_immutable
      BEFORE UPDATE OR DELETE ON public.owner_membership_decisions
      FOR EACH ROW EXECUTE FUNCTION public.platform_protect_immutable_history();

      CREATE TRIGGER owner_membership_decisions_reject_truncate
      BEFORE TRUNCATE ON public.owner_membership_decisions
      FOR EACH STATEMENT EXECUTE FUNCTION public.platform_protect_immutable_history();

      CREATE FUNCTION public.platform_protect_brand_owner_membership()
      RETURNS trigger
      LANGUAGE plpgsql
      SECURITY INVOKER
      SET search_path = pg_catalog, public
      AS $function$
      DECLARE
        v_other_active integer;
        v_brand_status text;
      BEGIN
        IF TG_OP = 'DELETE' THEN
          RAISE EXCEPTION USING ERRCODE = 'P0001', MESSAGE = 'Brand Owner Membership history cannot be deleted';
        END IF;

        IF to_jsonb(NEW) - ARRAY['status', 'effective_from', 'ended_at', 'end_reason',
          'transition_actor_type', 'transition_actor_id', 'lock_version', 'updated_at']
          IS DISTINCT FROM
          to_jsonb(OLD) - ARRAY['status', 'effective_from', 'ended_at', 'end_reason',
          'transition_actor_type', 'transition_actor_id', 'lock_version', 'updated_at'] THEN
          RAISE EXCEPTION USING ERRCODE = 'P0001', MESSAGE = 'Brand Owner Membership identity and history are immutable';
        END IF;

        IF OLD.status IN ('departed', 'revoked')
          OR (OLD.status = 'invited' AND NEW.status NOT IN ('active', 'revoked'))
          OR (OLD.status = 'active' AND NEW.status NOT IN ('suspended', 'departed', 'revoked'))
          OR (OLD.status = 'suspended' AND NEW.status NOT IN ('active', 'revoked')) THEN
          RAISE EXCEPTION USING ERRCODE = 'P0001', MESSAGE = 'Invalid Brand Owner Membership lifecycle transition';
        END IF;

        IF OLD.status = 'active' AND NEW.status <> 'active' THEN
          SELECT platform_status INTO v_brand_status
          FROM public.brands
          WHERE id = OLD.brand_id
          FOR UPDATE;

          SELECT COUNT(*) INTO v_other_active
          FROM public.brand_owner_memberships
          WHERE brand_id = OLD.brand_id
            AND id <> OLD.id
            AND status = 'active';

          IF v_brand_status <> 'closed' AND v_other_active = 0 THEN
            RAISE EXCEPTION USING ERRCODE = '23514', MESSAGE = 'An operating Brand must retain an active Owner';
          END IF;
        END IF;

        IF NEW.lock_version <> OLD.lock_version + 1 OR NEW.updated_at <= OLD.updated_at THEN
          RAISE EXCEPTION USING ERRCODE = 'P0001', MESSAGE = 'Brand Owner Membership transition must advance version and time';
        END IF;
        RETURN NEW;
      END
      $function$;

      CREATE TRIGGER brand_owner_memberships_protect_history
      BEFORE UPDATE OR DELETE ON public.brand_owner_memberships
      FOR EACH ROW EXECUTE FUNCTION public.platform_protect_brand_owner_membership();

      CREATE TRIGGER brand_owner_memberships_reject_truncate
      BEFORE TRUNCATE ON public.brand_owner_memberships
      FOR EACH STATEMENT EXECUTE FUNCTION public.platform_protect_immutable_history();

      CREATE FUNCTION public.platform_validate_owner_decision()
      RETURNS trigger
      LANGUAGE plpgsql
      SECURITY INVOKER
      SET search_path = pg_catalog, public
      AS $function$
      DECLARE
        v_target_identity uuid;
        v_decider_identity uuid;
        v_brand_id uuid;
        v_decider_brand uuid;
        v_decider_status text;
      BEGIN
        IF NEW.decider_type = 'brand_owner' THEN
          IF NEW.decider_membership_id IS NULL THEN
            RAISE EXCEPTION USING ERRCODE = '23514', MESSAGE = 'Owner decision requires membership evidence';
          END IF;

          SELECT target_owner_identity_id, brand_id
          INTO v_target_identity, v_brand_id
          FROM public.owner_membership_proposals
          WHERE id = NEW.proposal_id;

          SELECT owner_identity_id, brand_id, status
          INTO v_decider_identity, v_decider_brand, v_decider_status
          FROM public.brand_owner_memberships
          WHERE id = NEW.decider_membership_id;

          IF v_decider_identity = v_target_identity
            OR v_decider_brand <> v_brand_id
            OR v_decider_status <> 'active'
            OR NEW.decider_id <> v_decider_identity THEN
            RAISE EXCEPTION USING ERRCODE = '23514', MESSAGE = 'Owner decision scope or self-approval is invalid';
          END IF;
        ELSIF NEW.decider_membership_id IS NOT NULL THEN
          RAISE EXCEPTION USING ERRCODE = '23514', MESSAGE = 'Root decision cannot claim Owner membership evidence';
        END IF;
        RETURN NEW;
      END
      $function$;

      CREATE TRIGGER owner_membership_decisions_validate
      BEFORE INSERT ON public.owner_membership_decisions
      FOR EACH ROW EXECUTE FUNCTION public.platform_validate_owner_decision();
    SQL
  end

  def remove_history_guards
    execute <<~SQL
      DROP TRIGGER IF EXISTS owner_membership_decisions_validate ON public.owner_membership_decisions;
      DROP FUNCTION IF EXISTS public.platform_validate_owner_decision();
      DROP TRIGGER IF EXISTS brand_owner_memberships_reject_truncate ON public.brand_owner_memberships;
      DROP TRIGGER IF EXISTS brand_owner_memberships_protect_history ON public.brand_owner_memberships;
      DROP FUNCTION IF EXISTS public.platform_protect_brand_owner_membership();
      DROP TRIGGER IF EXISTS owner_membership_decisions_reject_truncate ON public.owner_membership_decisions;
      DROP TRIGGER IF EXISTS owner_membership_decisions_immutable ON public.owner_membership_decisions;
      DROP TRIGGER IF EXISTS platform_administration_events_reject_truncate ON public.platform_administration_events;
      DROP TRIGGER IF EXISTS platform_administration_events_immutable ON public.platform_administration_events;
      DROP FUNCTION IF EXISTS public.platform_protect_immutable_history();
      DROP TRIGGER IF EXISTS organizations_validate_compatibility_anchor ON public.organizations;
      DROP TRIGGER IF EXISTS brands_validate_compatibility_anchor ON public.brands;
      DROP FUNCTION IF EXISTS public.platform_validate_brand_anchor();
    SQL
  end

  def refuse_unsafe_rollback!
    protected_tables = %i[
      platform_root_identities owner_identities owner_invitations
      brand_owner_memberships owner_membership_proposals owner_membership_decisions
      workforce_access_invitations platform_support_access_grants
      platform_administration_events
    ]
    populated = protected_tables.select do |table|
      table_exists?(table) && select_value("SELECT EXISTS (SELECT 1 FROM #{quote_table_name(table)} LIMIT 1)")
    end
    unless populated.empty?
      raise ActiveRecord::MigrationError,
        "Platform Administration rollback refused because protected data exists in #{populated.join(', ')}"
    end

    nonlegacy_directory = select_value(<<~SQL)
      SELECT EXISTS (
        SELECT 1
        FROM public.organizations
        LEFT JOIN public.brands ON brands.organization_id = organizations.id
        WHERE brands.id IS NULL
           OR organizations.brand_id <> brands.id
           OR organizations.platform_status <> 'active'
           OR organizations.platform_metadata <> '{}'::jsonb
        UNION ALL
        SELECT 1
        FROM public.branches
        JOIN public.brands ON brands.id = branches.brand_id
        WHERE branches.organization_id <> brands.organization_id
           OR branches.platform_status <> 'active'
           OR branches.platform_metadata <> '{}'::jsonb
        UNION ALL
        SELECT 1
        FROM public.brands
        WHERE brands.platform_status <> 'active'
           OR brands.platform_metadata <> '{}'::jsonb
      )
    SQL
    if nonlegacy_directory
      raise ActiveRecord::MigrationError,
        "Platform Administration rollback refused because canonical directory data no longer matches the legacy hierarchy"
    end
  end
end
