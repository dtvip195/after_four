class EnforceBranchContextMixedVersionClock < ActiveRecord::Migration[8.1]
  LEGACY_WORKFORCE_SIGNATURE =
    "public.identity_select_workforce_branch(uuid, character varying, uuid)"
  CAS_WORKFORCE_SIGNATURE =
    "public.identity_compare_and_select_workforce_branch(uuid, character varying, uuid, integer)"
  WORKFORCE_TRIGGER_FUNCTION =
    "public.identity_enforce_workforce_branch_context_version()"
  OWNER_TRIGGER_FUNCTION =
    "public.identity_enforce_owner_branch_context_version()"

  def up
    create_version_triggers
    lock_down_function_privileges
  end

  def down
    raise ActiveRecord::IrreversibleMigration,
      "Branch context mixed-version protection requires forward recovery"
  end

  private

  def create_version_triggers
    execute <<~SQL
      CREATE FUNCTION public.identity_enforce_workforce_branch_context_version()
      RETURNS trigger
      LANGUAGE plpgsql
      SECURITY DEFINER
      SET search_path TO pg_catalog, pg_temp
      AS $function$
      BEGIN
        IF NEW.branch_context_version <> OLD.branch_context_version
           AND NEW.branch_context_version <> OLD.branch_context_version + 1 THEN
          RAISE EXCEPTION 'authentication_sessions_branch_context_version_step'
            USING ERRCODE = 'check_violation',
                  CONSTRAINT = 'authentication_sessions_branch_context_version_step';
        END IF;

        IF NEW.workforce_branch_membership_id IS DISTINCT FROM OLD.workforce_branch_membership_id
           AND NEW.branch_context_version = OLD.branch_context_version THEN
          NEW.branch_context_version := OLD.branch_context_version + 1;
        END IF;
        RETURN NEW;
      END;
      $function$;

      CREATE FUNCTION public.identity_enforce_owner_branch_context_version()
      RETURNS trigger
      LANGUAGE plpgsql
      SECURITY DEFINER
      SET search_path TO pg_catalog, pg_temp
      AS $function$
      BEGIN
        IF NEW.branch_context_version <> OLD.branch_context_version
           AND NEW.branch_context_version <> OLD.branch_context_version + 1 THEN
          RAISE EXCEPTION 'owner_sessions_branch_context_version_step'
            USING ERRCODE = 'check_violation',
                  CONSTRAINT = 'owner_sessions_branch_context_version_step';
        END IF;

        IF NEW.selected_branch_id IS DISTINCT FROM OLD.selected_branch_id
           AND NEW.branch_context_version = OLD.branch_context_version THEN
          NEW.branch_context_version := OLD.branch_context_version + 1;
        END IF;
        RETURN NEW;
      END;
      $function$;

      REVOKE ALL ON FUNCTION #{WORKFORCE_TRIGGER_FUNCTION} FROM PUBLIC;
      REVOKE ALL ON FUNCTION #{OWNER_TRIGGER_FUNCTION} FROM PUBLIC;

      CREATE TRIGGER authentication_sessions_enforce_branch_context_version
      BEFORE UPDATE OF workforce_branch_membership_id, branch_context_version
      ON public.authentication_sessions
      FOR EACH ROW
      EXECUTE FUNCTION public.identity_enforce_workforce_branch_context_version();

      CREATE TRIGGER owner_sessions_enforce_branch_context_version
      BEFORE UPDATE OF selected_branch_id, branch_context_version
      ON public.owner_authentication_sessions
      FOR EACH ROW
      EXECUTE FUNCTION public.identity_enforce_owner_branch_context_version();
    SQL
  end

  def lock_down_function_privileges
    runtime_role = "#{ENV.fetch('AFTER_FOUR_DATABASE_ROLE_PREFIX', 'after_four')}_runtime"
    unless runtime_role.match?(/\A[a-z][a-z0-9_]*\z/) && runtime_role.bytesize <= 63
      raise ActiveRecord::MigrationError, "Runtime database role name is invalid"
    end

    execute <<~SQL
      REVOKE ALL ON FUNCTION #{LEGACY_WORKFORCE_SIGNATURE} FROM PUBLIC;
      REVOKE ALL ON FUNCTION #{CAS_WORKFORCE_SIGNATURE} FROM PUBLIC;
      DO $grant$
      BEGIN
        IF EXISTS (SELECT 1 FROM pg_catalog.pg_roles WHERE rolname = '#{runtime_role}') THEN
          EXECUTE format(
            'GRANT EXECUTE ON FUNCTION #{LEGACY_WORKFORCE_SIGNATURE} TO %I',
            '#{runtime_role}'
          );
          EXECUTE format(
            'GRANT EXECUTE ON FUNCTION #{CAS_WORKFORCE_SIGNATURE} TO %I',
            '#{runtime_role}'
          );
        END IF;
      END;
      $grant$;
    SQL
  end
end
