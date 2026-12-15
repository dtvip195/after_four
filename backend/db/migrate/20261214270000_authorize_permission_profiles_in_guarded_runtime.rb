class AuthorizePermissionProfilesInGuardedRuntime < ActiveRecord::Migration[8.1]
  AUTHORITY_FUNCTIONS = %w[
    payment_financial_authority_is_current
    payment_refund_authority_is_current
    payment_review_authority_is_current
    reporting_daily_close_authority_is_current
  ].freeze
  AUTHORITY_SIGNATURE = [
    "character varying", *Array.new(5, "uuid"), "character varying", "character varying",
    *Array.new(3, "uuid"), "timestamp with time zone"
  ].join(", ").freeze
  TARGET_AUTHORIZATION = <<~SQL.freeze
      IF public.access_control_permission_profile_authority_is_current(
        p_session_secret, p_actor_id, p_organization_id, p_branch_id,
        p_session_id, p_capability, p_role_assignment_reference, p_authorized_at
      ) THEN
        RETURN true;
      END IF;
  SQL

  def up
    execute <<~SQL
      CREATE FUNCTION public.access_control_permission_profile_authority_is_current(
        p_session_secret varchar,
        p_actor_id uuid,
        p_organization_id uuid,
        p_branch_id uuid,
        p_session_id uuid,
        p_capability varchar,
        p_membership_id uuid,
        p_authorized_at timestamptz
      ) RETURNS boolean
      LANGUAGE plpgsql
      SECURITY DEFINER
      SET search_path = pg_catalog, pg_temp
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
          JOIN public.permission_grants AS grants
            ON grants.permission_profile_revision_id = revisions.id
           AND grants.capability_code = p_capability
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
           AND branches.organization_id = p_organization_id
           AND branches.platform_status = 'active'
           AND revisions.status IN ('published', 'superseded')
           AND profiles.status = 'active'
           AND (
             p_capability NOT IN (
               'pos.reporting.daily_close.read',
               'pos.reporting.daily_close.prepare',
               'pos.reporting.daily_close.finalize'
             )
             OR EXISTS (
               SELECT 1
                 FROM public.report_permission_grants AS report_grants
                WHERE report_grants.permission_profile_revision_id = revisions.id
                  AND report_grants.report_category IN ('sales', 'all')
                  AND report_grants.period_scope = 'daily'
                  AND report_grants.branch_scope IN (
                    'current_branch', 'assigned_branches', 'all_brand_branches'
                  )
             )
           )
         FOR SHARE OF sessions, users, memberships, branches, revisions, profiles, grants;
        RETURN COALESCE(v_authorized, false);
      END;
      $function$;

      REVOKE ALL ON FUNCTION public.access_control_permission_profile_authority_is_current(
        varchar, uuid, uuid, uuid, uuid, varchar, uuid, timestamptz
      ) FROM PUBLIC;
    SQL

    AUTHORITY_FUNCTIONS.each { |name| inject_target_authorization!(name) }
  end

  def down
    AUTHORITY_FUNCTIONS.each { |name| remove_target_authorization!(name) }
    execute <<~SQL
      DROP FUNCTION public.access_control_permission_profile_authority_is_current(
        varchar, uuid, uuid, uuid, uuid, varchar, uuid, timestamptz
      )
    SQL
  end

  private

  def inject_target_authorization!(name)
    definition = authority_definition(name)
    raise "#{name} already has target Permission Profile authorization" if
      definition.include?(TARGET_AUTHORIZATION.strip)

    updated = definition.sub("BEGIN\n", "BEGIN\n#{TARGET_AUTHORIZATION}")
    raise "Could not locate #{name} function body" if updated == definition

    execute updated
  end

  def remove_target_authorization!(name)
    definition = authority_definition(name)
    updated = definition.sub(TARGET_AUTHORIZATION, "")
    raise "Could not locate target authorization in #{name}" if updated == definition

    execute updated
  end

  def authority_definition(name)
    connection.select_value(<<~SQL)
      SELECT pg_get_functiondef('public.#{name}(#{AUTHORITY_SIGNATURE})'::regprocedure)
    SQL
  end
end
