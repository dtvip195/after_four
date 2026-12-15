class AddBrandScopedWorkforceAuthentication < ActiveRecord::Migration[8.1]
  def up
    execute <<~SQL
      CREATE FUNCTION public.identity_authenticate_brand_credentials(
        p_brand_identifier varchar,
        p_username varchar,
        p_password varchar
      ) RETURNS TABLE(
        user_id uuid,
        brand_id uuid,
        session_id uuid,
        session_secret varchar,
        csrf_token varchar,
        idle_expires_at timestamptz,
        absolute_expires_at timestamptz,
        account_name varchar,
        classification varchar
      )
      LANGUAGE plpgsql
      SECURITY DEFINER
      SET search_path TO pg_catalog, pg_temp
      AS $function$
      DECLARE
        v_brand public.brands%ROWTYPE;
        v_user public.users%ROWTYPE;
        v_user_found boolean := false;
        v_password_digest varchar := '$2a$12$dq85BXQldA2vG8XYS2G.s.e2Dd6Fxu/uAQPZnCVOihRDkt4IV3cNm';
        v_password_valid boolean := false;
        v_now timestamptz := clock_timestamp();
        v_session_id uuid;
        v_session_secret varchar;
        v_csrf_token varchar;
        v_idle_expires_at timestamptz;
        v_absolute_expires_at timestamptz;
      BEGIN
        IF p_brand_identifier IS NOT NULL AND length(btrim(p_brand_identifier)) BETWEEN 1 AND 100 THEN
          SELECT brands.* INTO v_brand
          FROM public.brands AS brands
          WHERE brands.platform_status = 'active'
            AND (brands.id::text = lower(btrim(p_brand_identifier))
              OR lower(brands.slug) = lower(btrim(p_brand_identifier)))
          LIMIT 1;
        END IF;

        IF v_brand.id IS NOT NULL AND p_username IS NOT NULL
          AND length(btrim(p_username)) BETWEEN 3 AND 100 THEN
          SELECT users.* INTO v_user
          FROM public.users AS users
          WHERE users.brand_id = v_brand.id
            AND lower(users.username) = lower(btrim(p_username))
          FOR UPDATE;
          IF FOUND THEN
            v_user_found := true;
            v_password_digest := v_user.encrypted_password;
          END IF;
        END IF;

        IF p_password IS NOT NULL AND length(p_password) BETWEEN 1 AND 128
          AND v_password_digest COLLATE "C" ~ '^\\$2[aby]\\$[0-9]{2}\\$[./A-Za-z0-9]{53}$' THEN
          v_password_valid := public.crypt(p_password, v_password_digest) = v_password_digest;
        ELSE
          PERFORM public.crypt(COALESCE(p_password, ''),
            '$2a$12$dq85BXQldA2vG8XYS2G.s.e2Dd6Fxu/uAQPZnCVOihRDkt4IV3cNm');
        END IF;

        IF NOT v_user_found OR v_user.status <> 'active' THEN
          RETURN;
        END IF;
        IF v_user.locked_at IS NOT NULL AND v_user.locked_at > v_now - interval '15 minutes' THEN
          RETURN;
        END IF;

        IF NOT v_password_valid THEN
          UPDATE public.users
          SET failed_attempts = CASE
                WHEN locked_at IS NOT NULL AND locked_at <= v_now - interval '15 minutes' THEN 1
                ELSE failed_attempts + 1
              END,
              locked_at = CASE
                WHEN locked_at IS NOT NULL AND locked_at <= v_now - interval '15 minutes' THEN NULL
                WHEN failed_attempts + 1 >= 5 THEN COALESCE(locked_at, v_now)
                ELSE locked_at
              END,
              lock_version = lock_version + 1,
              updated_at = GREATEST(v_now, updated_at + interval '1 microsecond')
          WHERE id = v_user.id;
          RETURN;
        END IF;

        IF v_user.failed_attempts <> 0 OR v_user.locked_at IS NOT NULL THEN
          UPDATE public.users
          SET failed_attempts = 0,
              locked_at = NULL,
              lock_version = lock_version + 1,
              updated_at = GREATEST(v_now, updated_at + interval '1 microsecond')
          WHERE id = v_user.id;
        END IF;

        v_session_id := public.gen_random_uuid();
        v_session_secret := rtrim(translate(
          replace(encode(public.gen_random_bytes(32), 'base64'), chr(10), ''), '+/', '-_'
        ), '=');
        v_csrf_token := rtrim(translate(
          replace(encode(public.gen_random_bytes(32), 'base64'), chr(10), ''), '+/', '-_'
        ), '=');
        v_absolute_expires_at := v_now + interval '12 hours';
        v_idle_expires_at := v_now + interval '30 minutes';

        INSERT INTO public.authentication_sessions (
          id, user_id, brand_id, workforce_branch_membership_id, security_version,
          secret_verifier_digest, csrf_verifier_digest,
          authenticated_at, last_seen_at, idle_expires_at, absolute_expires_at,
          lock_version, created_at, updated_at
        ) VALUES (
          v_session_id, v_user.id, v_user.brand_id, NULL, v_user.security_version,
          encode(public.digest(convert_to(v_session_secret, 'UTF8'), 'sha256'), 'hex'),
          encode(public.digest(convert_to(v_csrf_token, 'UTF8'), 'sha256'), 'hex'),
          v_now, v_now, v_idle_expires_at, v_absolute_expires_at,
          0, v_now, v_now
        );

        RETURN QUERY SELECT
          v_user.id, v_user.brand_id, v_session_id, v_session_secret, v_csrf_token,
          v_idle_expires_at, v_absolute_expires_at, v_user.account_name, v_user.classification;
      END;
      $function$;
    SQL

    execute session_function_sql("identity_authenticate_brand_session", renew: true)
    execute session_function_sql("identity_validate_brand_session", renew: false)

    execute <<~SQL
      CREATE FUNCTION public.identity_verify_brand_session_csrf(
        p_session_id uuid,
        p_user_id uuid,
        p_session_secret varchar,
        p_csrf_token varchar
      ) RETURNS boolean
      LANGUAGE plpgsql
      SECURITY DEFINER
      SET search_path TO pg_catalog, pg_temp
      AS $function$
      DECLARE
        v_session public.authentication_sessions%ROWTYPE;
        v_user public.users%ROWTYPE;
        v_now timestamptz := clock_timestamp();
      BEGIN
        IF p_session_id IS NULL OR p_user_id IS NULL
          OR p_session_secret IS NULL OR length(p_session_secret) NOT BETWEEN 32 AND 128
          OR p_csrf_token IS NULL OR length(p_csrf_token) NOT BETWEEN 32 AND 128 THEN
          RETURN false;
        END IF;

        SELECT sessions.* INTO v_session
        FROM public.authentication_sessions AS sessions
        WHERE sessions.id = p_session_id AND sessions.user_id = p_user_id
        FOR SHARE;
        IF NOT FOUND THEN RETURN false; END IF;

        SELECT users.* INTO v_user FROM public.users AS users
        WHERE users.id = v_session.user_id FOR SHARE;
        IF NOT FOUND THEN RETURN false; END IF;

        RETURN v_session.secret_verifier_digest = encode(
            public.digest(convert_to(p_session_secret, 'UTF8'), 'sha256'), 'hex'
          )
          AND v_session.csrf_verifier_digest = encode(
            public.digest(convert_to(p_csrf_token, 'UTF8'), 'sha256'), 'hex'
          )
          AND v_session.revoked_at IS NULL
          AND v_now < v_session.idle_expires_at
          AND v_now < v_session.absolute_expires_at
          AND v_session.brand_id = v_user.brand_id
          AND v_session.security_version = v_user.security_version
          AND v_user.status = 'active'
          AND (v_user.locked_at IS NULL OR v_user.locked_at <= v_now - interval '15 minutes');
      END;
      $function$;
    SQL

    execute <<~SQL
      CREATE FUNCTION public.identity_select_workforce_branch(
        p_session_id uuid,
        p_session_secret varchar,
        p_membership_id uuid
      ) RETURNS boolean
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
          OR length(p_session_secret) NOT BETWEEN 32 AND 128 THEN
          RETURN false;
        END IF;

        SELECT sessions.* INTO v_session FROM public.authentication_sessions AS sessions
        WHERE sessions.id = p_session_id FOR UPDATE;
        IF NOT FOUND THEN RETURN false; END IF;
        SELECT users.* INTO v_user FROM public.users AS users
        WHERE users.id = v_session.user_id FOR SHARE;
        IF NOT FOUND THEN RETURN false; END IF;

        IF v_session.secret_verifier_digest <> encode(
            public.digest(convert_to(p_session_secret, 'UTF8'), 'sha256'), 'hex'
          ) OR v_session.revoked_at IS NOT NULL
          OR v_now >= v_session.idle_expires_at OR v_now >= v_session.absolute_expires_at
          OR v_session.brand_id <> v_user.brand_id
          OR v_session.security_version <> v_user.security_version
          OR v_user.status <> 'active' THEN
          RETURN false;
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
        IF NOT FOUND THEN RETURN false; END IF;

        UPDATE public.authentication_sessions
        SET workforce_branch_membership_id = v_membership.id,
            lock_version = lock_version + 1,
            updated_at = GREATEST(v_now, updated_at + interval '1 microsecond')
        WHERE id = v_session.id;
        RETURN true;
      END;
      $function$;
    SQL
  end

  def down
    execute "DROP FUNCTION IF EXISTS public.identity_select_workforce_branch(uuid, varchar, uuid)"
    execute "DROP FUNCTION IF EXISTS public.identity_verify_brand_session_csrf(uuid, uuid, varchar, varchar)"
    execute "DROP FUNCTION IF EXISTS public.identity_validate_brand_session(uuid, varchar)"
    execute "DROP FUNCTION IF EXISTS public.identity_authenticate_brand_session(uuid, varchar)"
    execute "DROP FUNCTION IF EXISTS public.identity_authenticate_brand_credentials(varchar, varchar, varchar)"
  end

  private

  def session_function_sql(name, renew:)
    update = if renew
      <<~SQL.squish
        v_idle_expires_at := LEAST(v_now + interval '30 minutes', v_session.absolute_expires_at);
        UPDATE public.authentication_sessions
        SET last_seen_at = v_now,
            idle_expires_at = v_idle_expires_at,
            lock_version = lock_version + 1,
            updated_at = GREATEST(v_now, updated_at + interval '1 microsecond')
        WHERE id = v_session.id;
      SQL
    else
      "v_idle_expires_at := v_session.idle_expires_at;"
    end

    <<~SQL
      CREATE FUNCTION public.#{name}(
        p_session_id uuid,
        p_session_secret varchar
      ) RETURNS TABLE(
        user_id uuid,
        organization_id uuid,
        brand_id uuid,
        branch_id uuid,
        workforce_branch_membership_id uuid,
        session_id uuid,
        security_version integer,
        idle_expires_at timestamptz,
        absolute_expires_at timestamptz
      )
      LANGUAGE plpgsql
      SECURITY DEFINER
      SET search_path TO pg_catalog, pg_temp
      AS $function$
      DECLARE
        v_session public.authentication_sessions%ROWTYPE;
        v_user public.users%ROWTYPE;
        v_membership public.workforce_branch_memberships%ROWTYPE;
        v_branch public.branches%ROWTYPE;
        v_now timestamptz := clock_timestamp();
        v_secret_digest varchar;
        v_idle_expires_at timestamptz;
      BEGIN
        IF p_session_id IS NULL OR p_session_secret IS NULL
          OR length(p_session_secret) NOT BETWEEN 32 AND 128 THEN
          RETURN;
        END IF;
        v_secret_digest := encode(
          public.digest(convert_to(p_session_secret, 'UTF8'), 'sha256'), 'hex'
        );

        SELECT sessions.* INTO v_session FROM public.authentication_sessions AS sessions
        WHERE sessions.id = p_session_id #{renew ? "FOR UPDATE" : ""};
        IF NOT FOUND THEN RETURN; END IF;
        SELECT users.* INTO v_user FROM public.users AS users
        WHERE users.id = v_session.user_id FOR SHARE;
        IF NOT FOUND THEN RETURN; END IF;

        IF v_session.secret_verifier_digest <> v_secret_digest
          OR v_session.revoked_at IS NOT NULL
          OR v_now >= v_session.idle_expires_at OR v_now >= v_session.absolute_expires_at
          OR v_session.brand_id IS NULL OR v_session.brand_id <> v_user.brand_id
          OR v_session.security_version <> v_user.security_version
          OR v_user.status <> 'active'
          OR (v_user.locked_at IS NOT NULL AND v_user.locked_at > v_now - interval '15 minutes') THEN
          RETURN;
        END IF;

        IF v_session.workforce_branch_membership_id IS NOT NULL THEN
          SELECT memberships.* INTO v_membership
          FROM public.workforce_branch_memberships AS memberships
          JOIN public.permission_profile_revisions AS revisions
            ON revisions.id = memberships.permission_profile_revision_id
           AND revisions.status IN ('published', 'superseded')
          JOIN public.permission_profiles AS profiles
            ON profiles.id = revisions.permission_profile_id AND profiles.status = 'active'
          WHERE memberships.id = v_session.workforce_branch_membership_id
            AND memberships.user_id = v_user.id
            AND memberships.brand_id = v_user.brand_id
            AND memberships.status = 'active';
          IF FOUND THEN
            SELECT branches.* INTO v_branch FROM public.branches AS branches
            WHERE branches.id = v_membership.branch_id
              AND branches.brand_id = v_user.brand_id
              AND branches.platform_status = 'active';
          END IF;
        END IF;

        #{update}

        RETURN QUERY SELECT
          v_user.id,
          v_branch.organization_id,
          v_user.brand_id,
          v_branch.id,
          v_membership.id,
          v_session.id,
          v_session.security_version,
          v_idle_expires_at,
          v_session.absolute_expires_at;
      END;
      $function$;
    SQL
  end
end
