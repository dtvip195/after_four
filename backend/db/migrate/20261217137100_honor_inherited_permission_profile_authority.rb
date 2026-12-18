class HonorInheritedPermissionProfileAuthority < ActiveRecord::Migration[8.1]
  def up
    execute <<~SQL
      CREATE OR REPLACE FUNCTION public.access_control_permission_profile_authority_is_current(
        p_session_secret character varying,
        p_actor_id uuid,
        p_brand_id uuid,
        p_branch_id uuid,
        p_session_id uuid,
        p_capability character varying,
        p_membership_id uuid,
        p_authorized_at timestamp with time zone
      ) RETURNS boolean
      LANGUAGE plpgsql
      SECURITY DEFINER
      SET search_path TO pg_catalog, pg_temp
      AS $function$
      DECLARE
        v_now timestamptz := clock_timestamp();
        v_authorized boolean;
      BEGIN
        IF p_session_secret IS NULL
           OR p_capability IS NULL
           OR p_authorized_at > v_now + interval '5 seconds'
           OR p_authorized_at < v_now - interval '5 minutes' THEN
          RETURN false;
        END IF;

        SELECT true
          INTO v_authorized
          FROM public.authentication_sessions AS sessions
          JOIN public.users AS users
            ON users.id = sessions.user_id
           AND users.brand_id = sessions.brand_id
           AND users.security_version = sessions.security_version
          JOIN public.workforce_branch_memberships AS memberships
            ON memberships.id = sessions.workforce_branch_membership_id
           AND memberships.id = p_membership_id
           AND memberships.user_id = users.id
           AND memberships.brand_id = users.brand_id
          JOIN public.branches AS branches
            ON branches.id = memberships.branch_id
           AND branches.brand_id = memberships.brand_id
          JOIN public.permission_profile_revisions AS revisions
            ON revisions.id = memberships.permission_profile_revision_id
           AND revisions.brand_id = memberships.brand_id
          JOIN public.permission_profiles AS profiles
            ON profiles.id = revisions.permission_profile_id
           AND profiles.brand_id = revisions.brand_id
         WHERE sessions.id = p_session_id
           AND sessions.user_id = p_actor_id
           AND sessions.secret_verifier_digest = encode(
             sha256(convert_to(p_session_secret, 'UTF8')), 'hex'
           )
           AND sessions.revoked_at IS NULL
           AND v_now < sessions.idle_expires_at
           AND v_now < sessions.absolute_expires_at
           AND users.status = 'active'
           AND memberships.status = 'active'
           AND branches.id = p_branch_id
           AND branches.brand_id = p_brand_id
           AND branches.platform_status = 'active'
           AND revisions.status IN ('published', 'superseded')
           AND profiles.status = 'active'
           AND EXISTS (
             WITH RECURSIVE revision_chain(id, parent_id) AS (
               SELECT revisions.id, revisions.parent_permission_profile_revision_id
               UNION
               SELECT parents.id, parents.parent_permission_profile_revision_id
                 FROM public.permission_profile_revisions AS parents
                 JOIN revision_chain AS children ON parents.id = children.parent_id
                 JOIN public.permission_profiles AS parent_profiles
                   ON parent_profiles.id = parents.permission_profile_id
                  AND parent_profiles.brand_id = parents.brand_id
                  AND parent_profiles.status = 'active'
                WHERE parents.brand_id = p_brand_id
                  AND parents.status IN ('published', 'superseded')
             )
             SELECT 1
               FROM revision_chain
               JOIN public.permission_grants AS effective_grants
                 ON effective_grants.permission_profile_revision_id = revision_chain.id
                AND effective_grants.capability_code = p_capability
           )
           AND (
             p_capability NOT IN (
               'pos.reporting.daily_close.read',
               'pos.reporting.daily_close.prepare',
               'pos.reporting.daily_close.finalize'
             )
             OR EXISTS (
               WITH RECURSIVE report_revision_chain(id, parent_id) AS (
                 SELECT revisions.id, revisions.parent_permission_profile_revision_id
                 UNION
                 SELECT parents.id, parents.parent_permission_profile_revision_id
                   FROM public.permission_profile_revisions AS parents
                   JOIN report_revision_chain AS children ON parents.id = children.parent_id
                   JOIN public.permission_profiles AS parent_profiles
                     ON parent_profiles.id = parents.permission_profile_id
                    AND parent_profiles.brand_id = parents.brand_id
                    AND parent_profiles.status = 'active'
                  WHERE parents.brand_id = p_brand_id
                    AND parents.status IN ('published', 'superseded')
               )
               SELECT 1
                 FROM report_revision_chain
                 JOIN public.report_permission_grants AS report_grants
                   ON report_grants.permission_profile_revision_id = report_revision_chain.id
                  AND report_grants.report_category IN ('sales', 'all')
                  AND report_grants.period_scope = 'daily'
                  AND report_grants.branch_scope IN (
                    'current_branch', 'assigned_branches', 'all_brand_branches'
                  )
             )
           )
         FOR SHARE OF sessions, users, memberships, branches, revisions, profiles;
        RETURN COALESCE(v_authorized, false);
      END;
      $function$;

      REVOKE ALL ON FUNCTION public.access_control_permission_profile_authority_is_current(
        character varying, uuid, uuid, uuid, uuid, character varying, uuid, timestamp with time zone
      ) FROM PUBLIC;
    SQL
  end

  def down
    raise ActiveRecord::IrreversibleMigration,
      "Removing inherited capability validation could revoke currently valid runtime authority"
  end
end
