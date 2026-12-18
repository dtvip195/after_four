class AddBranchContextCompareAndSet < ActiveRecord::Migration[8.1]
  def up
    add_column :authentication_sessions, :branch_context_version, :integer,
      null: false, default: 0
    add_column :owner_authentication_sessions, :branch_context_version, :integer,
      null: false, default: 0
    add_check_constraint :authentication_sessions,
      "branch_context_version >= 0",
      name: "authentication_sessions_branch_context_version_nonnegative"
    add_check_constraint :owner_authentication_sessions,
      "branch_context_version >= 0",
      name: "owner_sessions_branch_context_version_nonnegative"

    execute <<~SQL
      CREATE FUNCTION public.identity_compare_and_select_workforce_branch(
        p_session_id uuid,
        p_session_secret character varying,
        p_membership_id uuid,
        p_expected_version integer
      ) RETURNS TABLE(selection_status character varying, branch_context_version integer,
        selected_membership_id uuid)
      LANGUAGE plpgsql
      SECURITY DEFINER
      SET search_path TO pg_catalog, pg_temp
      AS $function$
      DECLARE
        v_session public.authentication_sessions%ROWTYPE;
        v_user public.users%ROWTYPE;
        v_membership public.workforce_branch_memberships%ROWTYPE;
        v_now timestamptz := clock_timestamp();
      BEGIN
        IF p_session_id IS NULL OR p_membership_id IS NULL OR p_session_secret IS NULL
          OR length(p_session_secret) NOT BETWEEN 32 AND 128
          OR p_expected_version IS NULL OR p_expected_version < 0 THEN
          RETURN QUERY SELECT 'denied'::varchar, NULL::integer, NULL::uuid;
          RETURN;
        END IF;

        SELECT sessions.* INTO v_session FROM public.authentication_sessions AS sessions
        WHERE sessions.id = p_session_id FOR UPDATE;
        IF NOT FOUND THEN
          RETURN QUERY SELECT 'denied'::varchar, NULL::integer, NULL::uuid;
          RETURN;
        END IF;
        SELECT users.* INTO v_user FROM public.users AS users
        WHERE users.id = v_session.user_id FOR SHARE;
        IF NOT FOUND THEN
          RETURN QUERY SELECT 'denied'::varchar, NULL::integer, NULL::uuid;
          RETURN;
        END IF;

        IF v_session.secret_verifier_digest <> encode(
            public.digest(convert_to(p_session_secret, 'UTF8'), 'sha256'), 'hex'
          ) OR v_session.revoked_at IS NOT NULL
          OR v_now >= v_session.idle_expires_at OR v_now >= v_session.absolute_expires_at
          OR v_session.brand_id <> v_user.brand_id
          OR v_session.security_version <> v_user.security_version
          OR v_user.status <> 'active' THEN
          RETURN QUERY SELECT 'denied'::varchar, NULL::integer, NULL::uuid;
          RETURN;
        END IF;

        IF v_session.branch_context_version <> p_expected_version THEN
          RETURN QUERY SELECT 'stale'::varchar, v_session.branch_context_version,
            v_session.workforce_branch_membership_id;
          RETURN;
        END IF;

        SELECT memberships.* INTO v_membership
        FROM public.workforce_branch_memberships AS memberships
        JOIN public.branches AS branches
          ON branches.id = memberships.branch_id
         AND branches.brand_id = memberships.brand_id
         AND branches.platform_status = 'active'
        JOIN public.permission_profile_revisions AS revisions
          ON revisions.id = memberships.permission_profile_revision_id
         AND revisions.brand_id = memberships.brand_id
         AND revisions.status IN ('published', 'superseded')
        JOIN public.permission_profiles AS profiles
          ON profiles.id = revisions.permission_profile_id
         AND profiles.brand_id = memberships.brand_id
         AND profiles.status = 'active'
        WHERE memberships.id = p_membership_id
          AND memberships.user_id = v_user.id
          AND memberships.brand_id = v_user.brand_id
          AND memberships.status = 'active'
        FOR SHARE OF memberships, branches, revisions, profiles;
        IF NOT FOUND THEN
          RETURN QUERY SELECT 'denied'::varchar, v_session.branch_context_version,
            v_session.workforce_branch_membership_id;
          RETURN;
        END IF;

        UPDATE public.authentication_sessions AS sessions
        SET workforce_branch_membership_id = v_membership.id,
            branch_context_version = sessions.branch_context_version + 1,
            lock_version = sessions.lock_version + 1,
            updated_at = GREATEST(v_now, sessions.updated_at + interval '1 microsecond')
        WHERE sessions.id = v_session.id;
        RETURN QUERY SELECT 'selected'::varchar, p_expected_version + 1, v_membership.id;
      END;
      $function$;
    SQL

    execute <<~SQL
      REVOKE ALL ON FUNCTION public.identity_compare_and_select_workforce_branch(
        uuid, character varying, uuid, integer
      ) FROM PUBLIC
    SQL
    runtime_role = "#{ENV.fetch('AFTER_FOUR_DATABASE_ROLE_PREFIX', 'after_four')}_runtime"
    unless runtime_role.match?(/\A[a-z][a-z0-9_]*\z/) && runtime_role.bytesize <= 63
      raise ActiveRecord::MigrationError, "Runtime database role name is invalid"
    end
    execute <<~SQL
      DO $grant$
      BEGIN
        IF EXISTS (SELECT 1 FROM pg_catalog.pg_roles WHERE rolname = '#{runtime_role}') THEN
          EXECUTE format(
            'GRANT EXECUTE ON FUNCTION public.identity_compare_and_select_workforce_branch' ||
            '(uuid, character varying, uuid, integer) TO %I',
            '#{runtime_role}'
          );
        END IF;
      END;
      $grant$;
    SQL
  end

  def down
    execute "DROP FUNCTION IF EXISTS public.identity_compare_and_select_workforce_branch(uuid, character varying, uuid, integer)"
    remove_check_constraint :owner_authentication_sessions,
      name: "owner_sessions_branch_context_version_nonnegative"
    remove_check_constraint :authentication_sessions,
      name: "authentication_sessions_branch_context_version_nonnegative"
    remove_column :owner_authentication_sessions, :branch_context_version
    remove_column :authentication_sessions, :branch_context_version
  end
end
