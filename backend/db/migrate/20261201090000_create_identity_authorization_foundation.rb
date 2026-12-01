class CreateIdentityAuthorizationFoundation < ActiveRecord::Migration[8.1]
  ZERO_UUID = "00000000-0000-0000-0000-000000000000"

  def up
    add_identity_scope_keys
    create_role_assignments
    create_user_employee_links
    create_session_mfa_assurances
    install_identity_history_protection
    install_session_revocation_enforcement
  end

  def down
    execute "DROP TRIGGER IF EXISTS users_revoke_sessions_after_security_change ON public.users"
    execute "DROP FUNCTION IF EXISTS public.identity_revoke_sessions_after_user_security_change()"
    execute "DROP TRIGGER IF EXISTS session_mfa_assurances_protect_history ON public.session_mfa_assurances"
    execute "DROP TRIGGER IF EXISTS session_mfa_assurances_validate_insert ON public.session_mfa_assurances"
    execute "DROP TRIGGER IF EXISTS session_mfa_assurances_reject_truncate ON public.session_mfa_assurances"
    execute "DROP TRIGGER IF EXISTS user_employee_links_protect_history ON public.user_employee_links"
    execute "DROP TRIGGER IF EXISTS user_employee_links_reject_truncate ON public.user_employee_links"
    execute "DROP TRIGGER IF EXISTS role_assignments_protect_history ON public.role_assignments"
    execute "DROP TRIGGER IF EXISTS role_assignments_reject_truncate ON public.role_assignments"
    execute "DROP FUNCTION IF EXISTS public.identity_reject_history_truncate()"
    execute "DROP FUNCTION IF EXISTS public.identity_protect_session_mfa_assurance()"
    execute "DROP FUNCTION IF EXISTS public.identity_protect_user_employee_link()"
    execute "DROP FUNCTION IF EXISTS public.identity_protect_role_assignment()"

    drop_table :session_mfa_assurances
    drop_table :user_employee_links
    drop_table :role_assignments

    remove_index :authentication_sessions, name: "uq_authentication_sessions_id_user"
    remove_index :users, name: "uq_users_id_organization"
  end

  private

  def add_identity_scope_keys
    add_index :users, [ :id, :organization_id ], unique: true,
      name: "uq_users_id_organization"
    add_index :authentication_sessions, [ :id, :user_id ], unique: true,
      name: "uq_authentication_sessions_id_user"
  end

  def create_role_assignments
    create_table :role_assignments, id: :uuid do |t|
      t.uuid :user_id, null: false
      t.uuid :organization_id, null: false
      t.uuid :brand_id
      t.uuid :branch_id
      t.string :role_code, null: false, limit: 32
      t.datetime :effective_from, null: false
      t.datetime :effective_until
      t.uuid :owner_approval_reference, null: false
      t.uuid :approved_by_user_id, null: false
      t.datetime :terminated_at
      t.uuid :termination_approval_reference
      t.uuid :terminated_by_user_id
      t.integer :lock_version, null: false, default: 0
      t.timestamps
    end

    add_foreign_key :role_assignments, :organizations, on_delete: :restrict
    add_foreign_key :role_assignments, :users, column: [ :user_id, :organization_id ],
      primary_key: [ :id, :organization_id ], name: "fk_role_assignments_user_organization",
      on_delete: :restrict
    add_foreign_key :role_assignments, :users, column: [ :approved_by_user_id, :organization_id ],
      primary_key: [ :id, :organization_id ], name: "fk_role_assignments_approver_organization",
      on_delete: :restrict
    add_foreign_key :role_assignments, :users, column: [ :terminated_by_user_id, :organization_id ],
      primary_key: [ :id, :organization_id ], name: "fk_role_assignments_terminator_organization",
      on_delete: :restrict
    add_foreign_key :role_assignments, :brands, column: [ :brand_id, :organization_id ],
      primary_key: [ :id, :organization_id ], name: "fk_role_assignments_brand_organization",
      on_delete: :restrict
    add_foreign_key :role_assignments, :branches, column: [ :branch_id, :brand_id ],
      primary_key: [ :id, :brand_id ], name: "fk_role_assignments_branch_brand",
      on_delete: :restrict

    add_index :role_assignments, [ :organization_id, :user_id, :effective_from ],
      name: "ix_role_assignments_user_effective"
    add_index :role_assignments, [ :organization_id, :branch_id, :effective_from ],
      name: "ix_role_assignments_branch_effective"
    add_index :role_assignments, :owner_approval_reference, unique: true,
      name: "uq_role_assignments_owner_approval"

    add_check_constraint :role_assignments,
      "role_code IN ('owner', 'branch_manager', 'staff')",
      name: "role_assignments_role_code_allowed"
    add_check_constraint :role_assignments,
      "(role_code = 'owner' AND brand_id IS NULL AND branch_id IS NULL) OR " \
      "(role_code IN ('branch_manager', 'staff') AND brand_id IS NOT NULL AND branch_id IS NOT NULL)",
      name: "role_assignments_scope_matches_role"
    add_check_constraint :role_assignments,
      "effective_until IS NULL OR effective_until > effective_from",
      name: "role_assignments_effective_interval"
    add_check_constraint :role_assignments,
      "approved_by_user_id <> user_id",
      name: "role_assignments_no_self_approval"
    add_check_constraint :role_assignments,
      "owner_approval_reference <> '#{ZERO_UUID}'::uuid",
      name: "role_assignments_approval_reference_nonzero"
    add_check_constraint :role_assignments,
      "terminated_at IS NULL OR terminated_at >= effective_from",
      name: "role_assignments_termination_after_start"
    add_check_constraint :role_assignments,
      "terminated_at IS NULL OR effective_until IS NULL OR terminated_at < effective_until",
      name: "role_assignments_termination_before_scheduled_end"
    add_check_constraint :role_assignments,
      "(terminated_at IS NULL) = (termination_approval_reference IS NULL) AND " \
      "(terminated_at IS NULL) = (terminated_by_user_id IS NULL)",
      name: "role_assignments_termination_triplet"
    add_check_constraint :role_assignments,
      "termination_approval_reference IS NULL OR termination_approval_reference <> '#{ZERO_UUID}'::uuid",
      name: "role_assignments_termination_reference_nonzero"
    add_check_constraint :role_assignments, "lock_version >= 0",
      name: "role_assignments_lock_version_nonnegative"

    execute <<~SQL
      ALTER TABLE public.role_assignments
        ADD CONSTRAINT role_assignments_no_overlapping_authority
        EXCLUDE USING gist (
          organization_id public.gist_uuid_ops WITH =,
          user_id public.gist_uuid_ops WITH =,
          COALESCE(branch_id, '#{ZERO_UUID}'::uuid) public.gist_uuid_ops WITH =,
          tstzrange(effective_from, COALESCE(terminated_at, effective_until), '[)') WITH &&
        ) DEFERRABLE INITIALLY DEFERRED;
    SQL
  end

  def create_user_employee_links
    create_table :user_employee_links, id: :uuid do |t|
      t.uuid :user_id, null: false
      t.uuid :employee_id, null: false
      t.uuid :organization_id, null: false
      t.datetime :effective_from, null: false
      t.datetime :effective_until
      t.uuid :owner_approval_reference, null: false
      t.uuid :approved_by_user_id, null: false
      t.datetime :terminated_at
      t.uuid :termination_approval_reference
      t.uuid :terminated_by_user_id
      t.integer :lock_version, null: false, default: 0
      t.timestamps
    end

    add_foreign_key :user_employee_links, :organizations, on_delete: :restrict
    add_foreign_key :user_employee_links, :users, column: [ :user_id, :organization_id ],
      primary_key: [ :id, :organization_id ], name: "fk_user_employee_links_user_organization",
      on_delete: :restrict
    add_foreign_key :user_employee_links, :employees, column: [ :employee_id, :organization_id ],
      primary_key: [ :id, :organization_id ], name: "fk_user_employee_links_employee_organization",
      on_delete: :restrict
    add_foreign_key :user_employee_links, :users, column: [ :approved_by_user_id, :organization_id ],
      primary_key: [ :id, :organization_id ], name: "fk_user_employee_links_approver_organization",
      on_delete: :restrict
    add_foreign_key :user_employee_links, :users, column: [ :terminated_by_user_id, :organization_id ],
      primary_key: [ :id, :organization_id ], name: "fk_user_employee_links_terminator_organization",
      on_delete: :restrict

    add_index :user_employee_links, [ :organization_id, :user_id, :effective_from ],
      name: "ix_user_employee_links_user_effective"
    add_index :user_employee_links, [ :organization_id, :employee_id, :effective_from ],
      name: "ix_user_employee_links_employee_effective"
    add_index :user_employee_links, :owner_approval_reference, unique: true,
      name: "uq_user_employee_links_owner_approval"

    add_check_constraint :user_employee_links,
      "effective_until IS NULL OR effective_until > effective_from",
      name: "user_employee_links_effective_interval"
    add_check_constraint :user_employee_links,
      "approved_by_user_id <> user_id",
      name: "user_employee_links_no_self_approval"
    add_check_constraint :user_employee_links,
      "owner_approval_reference <> '#{ZERO_UUID}'::uuid",
      name: "user_employee_links_approval_reference_nonzero"
    add_check_constraint :user_employee_links,
      "terminated_at IS NULL OR terminated_at >= effective_from",
      name: "user_employee_links_termination_after_start"
    add_check_constraint :user_employee_links,
      "terminated_at IS NULL OR effective_until IS NULL OR terminated_at < effective_until",
      name: "user_employee_links_termination_before_scheduled_end"
    add_check_constraint :user_employee_links,
      "(terminated_at IS NULL) = (termination_approval_reference IS NULL) AND " \
      "(terminated_at IS NULL) = (terminated_by_user_id IS NULL)",
      name: "user_employee_links_termination_triplet"
    add_check_constraint :user_employee_links,
      "termination_approval_reference IS NULL OR termination_approval_reference <> '#{ZERO_UUID}'::uuid",
      name: "user_employee_links_termination_reference_nonzero"
    add_check_constraint :user_employee_links, "lock_version >= 0",
      name: "user_employee_links_lock_version_nonnegative"

    execute <<~SQL
      ALTER TABLE public.user_employee_links
        ADD CONSTRAINT user_employee_links_no_overlapping_user
        EXCLUDE USING gist (
          organization_id public.gist_uuid_ops WITH =,
          user_id public.gist_uuid_ops WITH =,
          tstzrange(effective_from, COALESCE(terminated_at, effective_until), '[)') WITH &&
        ) DEFERRABLE INITIALLY DEFERRED;

      ALTER TABLE public.user_employee_links
        ADD CONSTRAINT user_employee_links_no_overlapping_employee
        EXCLUDE USING gist (
          organization_id public.gist_uuid_ops WITH =,
          employee_id public.gist_uuid_ops WITH =,
          tstzrange(effective_from, COALESCE(terminated_at, effective_until), '[)') WITH &&
        ) DEFERRABLE INITIALLY DEFERRED;
    SQL
  end

  def create_session_mfa_assurances
    create_table :session_mfa_assurances, id: :uuid do |t|
      t.uuid :session_id, null: false
      t.uuid :user_id, null: false
      t.uuid :organization_id, null: false
      t.uuid :branch_id
      t.string :action_code, null: false, limit: 120
      t.string :factor_class, null: false, limit: 32
      t.datetime :verified_at, null: false
      t.datetime :expires_at, null: false
      t.datetime :invalidated_at
      t.uuid :invalidation_reference
      t.timestamps
    end

    add_foreign_key :session_mfa_assurances, :authentication_sessions,
      column: [ :session_id, :user_id ], primary_key: [ :id, :user_id ],
      name: "fk_session_mfa_assurances_session_user", on_delete: :restrict
    add_foreign_key :session_mfa_assurances, :users,
      column: [ :user_id, :organization_id ], primary_key: [ :id, :organization_id ],
      name: "fk_session_mfa_assurances_user_organization", on_delete: :restrict
    add_foreign_key :session_mfa_assurances, :branches, on_delete: :restrict

    add_index :session_mfa_assurances,
      [ :session_id, :action_code, :branch_id, :verified_at ],
      name: "ix_session_mfa_assurances_lookup"
    add_index :session_mfa_assurances, :expires_at

    add_check_constraint :session_mfa_assurances,
      "action_code ~ '^[a-z][a-z0-9_.:-]{2,119}$'",
      name: "session_mfa_assurances_action_code_format"
    add_check_constraint :session_mfa_assurances,
      "factor_class IN ('totp', 'webauthn', 'hardware_key', 'recovery_dual_control', 'test')",
      name: "session_mfa_assurances_factor_class_allowed"
    add_check_constraint :session_mfa_assurances,
      "expires_at > verified_at",
      name: "session_mfa_assurances_positive_window"
    add_check_constraint :session_mfa_assurances,
      "created_at >= verified_at",
      name: "session_mfa_assurances_recorded_after_verification"
    add_check_constraint :session_mfa_assurances,
      "invalidated_at IS NULL OR invalidated_at >= verified_at",
      name: "session_mfa_assurances_invalidation_after_verification"
    add_check_constraint :session_mfa_assurances,
      "(invalidated_at IS NULL) = (invalidation_reference IS NULL)",
      name: "session_mfa_assurances_invalidation_pair"
  end

  def install_identity_history_protection
    execute <<~SQL
      CREATE FUNCTION public.identity_protect_role_assignment()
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

      CREATE TRIGGER role_assignments_protect_history
      BEFORE UPDATE OR DELETE ON public.role_assignments
      FOR EACH ROW EXECUTE FUNCTION public.identity_protect_role_assignment();

      CREATE FUNCTION public.identity_protect_user_employee_link()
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

      CREATE TRIGGER user_employee_links_protect_history
      BEFORE UPDATE OR DELETE ON public.user_employee_links
      FOR EACH ROW EXECUTE FUNCTION public.identity_protect_user_employee_link();

      CREATE FUNCTION public.identity_protect_session_mfa_assurance()
      RETURNS trigger
      LANGUAGE plpgsql
      SECURITY INVOKER
      SET search_path = pg_catalog, public
      AS $function$
      BEGIN
        IF TG_OP = 'INSERT' AND NEW.branch_id IS NOT NULL AND NOT EXISTS (
          SELECT 1
            FROM public.branches
            JOIN public.brands ON brands.id = branches.brand_id
           WHERE branches.id = NEW.branch_id
             AND brands.organization_id = NEW.organization_id
        ) THEN
          RAISE EXCEPTION USING ERRCODE = 'IMA03', MESSAGE = 'MFA assurance Branch scope mismatch';
        END IF;
        IF TG_OP = 'DELETE' THEN
          RAISE EXCEPTION USING ERRCODE = 'IMA01', MESSAGE = 'MFA assurance history cannot be deleted';
        END IF;
        IF TG_OP = 'UPDATE' THEN
          IF ROW(NEW.id, NEW.session_id, NEW.user_id, NEW.organization_id, NEW.branch_id,
                 NEW.action_code, NEW.factor_class, NEW.verified_at, NEW.expires_at, NEW.created_at)
             IS DISTINCT FROM
             ROW(OLD.id, OLD.session_id, OLD.user_id, OLD.organization_id, OLD.branch_id,
                 OLD.action_code, OLD.factor_class, OLD.verified_at, OLD.expires_at, OLD.created_at)
             OR OLD.invalidated_at IS NOT NULL
             OR NEW.invalidated_at IS NULL
             OR NEW.invalidation_reference IS NULL
             OR NEW.updated_at <= OLD.updated_at THEN
            RAISE EXCEPTION USING ERRCODE = 'IMA02', MESSAGE = 'invalid MFA assurance lifecycle transition';
          END IF;
        END IF;
        RETURN NEW;
      END
      $function$;

      CREATE TRIGGER session_mfa_assurances_protect_history
      BEFORE UPDATE OR DELETE ON public.session_mfa_assurances
      FOR EACH ROW EXECUTE FUNCTION public.identity_protect_session_mfa_assurance();

      CREATE TRIGGER session_mfa_assurances_validate_insert
      BEFORE INSERT ON public.session_mfa_assurances
      FOR EACH ROW EXECUTE FUNCTION public.identity_protect_session_mfa_assurance();

      CREATE FUNCTION public.identity_reject_history_truncate()
      RETURNS trigger
      LANGUAGE plpgsql
      SECURITY INVOKER
      SET search_path = pg_catalog, public
      AS $function$
      BEGIN
        RAISE EXCEPTION USING ERRCODE = 'IHT01', MESSAGE = 'Identity authorization history cannot be truncated';
      END
      $function$;

      CREATE TRIGGER role_assignments_reject_truncate
      BEFORE TRUNCATE ON public.role_assignments
      FOR EACH STATEMENT EXECUTE FUNCTION public.identity_reject_history_truncate();

      CREATE TRIGGER user_employee_links_reject_truncate
      BEFORE TRUNCATE ON public.user_employee_links
      FOR EACH STATEMENT EXECUTE FUNCTION public.identity_reject_history_truncate();

      CREATE TRIGGER session_mfa_assurances_reject_truncate
      BEFORE TRUNCATE ON public.session_mfa_assurances
      FOR EACH STATEMENT EXECUTE FUNCTION public.identity_reject_history_truncate();
    SQL
  end

  def install_session_revocation_enforcement
    execute <<~SQL
      CREATE FUNCTION public.identity_revoke_sessions_after_user_security_change()
      RETURNS trigger
      LANGUAGE plpgsql
      SECURITY INVOKER
      SET search_path = pg_catalog, public
      AS $function$
      DECLARE
        reason text;
        revoked_time timestamptz;
      BEGIN
        IF NEW.encrypted_password IS DISTINCT FROM OLD.encrypted_password THEN
          reason := 'credential_changed';
        ELSIF NEW.status IS DISTINCT FROM OLD.status AND NEW.status <> 'active' THEN
          reason := 'account_' || NEW.status;
        ELSE
          RETURN NEW;
        END IF;

        revoked_time := statement_timestamp();
        UPDATE public.authentication_sessions
           SET revoked_at = COALESCE(revoked_at, revoked_time),
               revocation_reason = COALESCE(revocation_reason, reason),
               updated_at = CASE WHEN revoked_at IS NULL THEN revoked_time ELSE updated_at END
         WHERE user_id = NEW.id
           AND revoked_at IS NULL;

        UPDATE public.session_mfa_assurances
           SET invalidated_at = COALESCE(invalidated_at, revoked_time),
               invalidation_reference = COALESCE(invalidation_reference, gen_random_uuid()),
               updated_at = CASE WHEN invalidated_at IS NULL THEN revoked_time ELSE updated_at END
         WHERE user_id = NEW.id
           AND invalidated_at IS NULL;
        RETURN NEW;
      END
      $function$;

      CREATE TRIGGER users_revoke_sessions_after_security_change
      AFTER UPDATE OF encrypted_password, status ON public.users
      FOR EACH ROW EXECUTE FUNCTION public.identity_revoke_sessions_after_user_security_change();
    SQL
  end
end
