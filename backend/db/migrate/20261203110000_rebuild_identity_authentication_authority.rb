class RebuildIdentityAuthenticationAuthority < ActiveRecord::Migration[8.1]
  FUNCTION_SIGNATURES = [
    "public.identity_record_authentication_attempt(uuid, boolean, timestamptz, integer)",
    "public.identity_issue_authentication_session(uuid, uuid, varchar, varchar, timestamptz)",
    "public.identity_authenticate_session(uuid, varchar, timestamptz, interval)",
    "public.identity_verify_session_csrf(uuid, uuid, varchar, timestamptz, interval)",
    "public.identity_revoke_authentication_session(uuid, varchar, timestamptz, varchar)",
    "public.identity_revoke_all_authentication_sessions(uuid, uuid, timestamptz, varchar, uuid)"
  ].freeze

  def up
    execute <<~SQL
      CREATE FUNCTION public.identity_record_authentication_attempt(
        p_user_id uuid,
        p_succeeded boolean,
        p_attempted_at timestamptz,
        p_maximum_attempts integer
      ) RETURNS void
      LANGUAGE plpgsql VOLATILE SECURITY DEFINER
      SET search_path = pg_catalog, pg_temp
      AS $function$
      BEGIN
        IF p_user_id IS NULL OR p_succeeded IS NULL OR p_attempted_at IS NULL
          OR NOT isfinite(p_attempted_at)
          OR p_maximum_attempts IS NULL OR p_maximum_attempts < 1 OR p_maximum_attempts > 100 THEN
          RAISE EXCEPTION 'Invalid authentication-attempt authority request' USING ERRCODE = '22023';
        END IF;

        IF p_succeeded THEN
          UPDATE public.users
          SET failed_attempts = 0,
              locked_at = NULL,
              lock_version = lock_version + 1,
              updated_at = GREATEST(p_attempted_at, updated_at + interval '1 microsecond')
          WHERE id = p_user_id AND status = 'active';
        ELSE
          UPDATE public.users
          SET failed_attempts = failed_attempts + 1,
              locked_at = CASE
                WHEN failed_attempts + 1 >= p_maximum_attempts
                  THEN COALESCE(locked_at, p_attempted_at)
                ELSE locked_at
              END,
              lock_version = lock_version + 1,
              updated_at = GREATEST(p_attempted_at, updated_at + interval '1 microsecond')
          WHERE id = p_user_id AND status = 'active';
        END IF;

        IF NOT FOUND THEN
          RAISE EXCEPTION 'Authentication User is unavailable' USING ERRCODE = '42501';
        END IF;
      END;
      $function$;

      CREATE FUNCTION public.identity_issue_authentication_session(
        p_user_id uuid,
        p_session_id uuid,
        p_secret_verifier_digest varchar,
        p_csrf_verifier_digest varchar,
        p_authenticated_at timestamptz
      ) RETURNS TABLE(
        user_id uuid,
        organization_id uuid,
        session_id uuid,
        idle_expires_at timestamptz,
        absolute_expires_at timestamptz
      )
      LANGUAGE plpgsql VOLATILE SECURITY DEFINER
      SET search_path = pg_catalog, pg_temp
      AS $function$
      DECLARE
        v_user public.users%ROWTYPE;
        v_absolute_expires_at timestamptz;
        v_idle_expires_at timestamptz;
      BEGIN
        IF p_user_id IS NULL OR p_session_id IS NULL OR p_authenticated_at IS NULL
          OR NOT isfinite(p_authenticated_at)
          OR p_secret_verifier_digest COLLATE "C" !~ '^[0-9a-f]{64}$'
          OR p_csrf_verifier_digest COLLATE "C" !~ '^[0-9a-f]{64}$' THEN
          RAISE EXCEPTION 'Invalid Session issue request' USING ERRCODE = '22023';
        END IF;

        SELECT users.* INTO STRICT v_user
        FROM public.users AS users
        WHERE users.id = p_user_id
        FOR SHARE;
        IF v_user.status <> 'active' OR v_user.locked_at IS NOT NULL THEN
          RAISE EXCEPTION 'Active unlocked User is required' USING ERRCODE = '42501';
        END IF;

        v_absolute_expires_at := p_authenticated_at + interval '12 hours';
        v_idle_expires_at := LEAST(
          p_authenticated_at + interval '30 minutes',
          v_absolute_expires_at
        );
        INSERT INTO public.authentication_sessions (
          id, user_id, secret_verifier_digest, csrf_verifier_digest,
          authenticated_at, last_seen_at, idle_expires_at, absolute_expires_at,
          lock_version, created_at, updated_at
        ) VALUES (
          p_session_id, p_user_id, p_secret_verifier_digest, p_csrf_verifier_digest,
          p_authenticated_at, p_authenticated_at, v_idle_expires_at, v_absolute_expires_at,
          0, p_authenticated_at, p_authenticated_at
        );

        RETURN QUERY SELECT
          v_user.id, v_user.organization_id, p_session_id,
          v_idle_expires_at, v_absolute_expires_at;
      EXCEPTION
        WHEN no_data_found THEN
          RAISE EXCEPTION 'Active unlocked User is required' USING ERRCODE = '42501';
      END;
      $function$;

      CREATE FUNCTION public.identity_authenticate_session(
        p_session_id uuid,
        p_secret_verifier_digest varchar,
        p_authenticated_at timestamptz,
        p_unlock_interval interval
      ) RETURNS TABLE(
        user_id uuid,
        organization_id uuid,
        session_id uuid,
        idle_expires_at timestamptz,
        absolute_expires_at timestamptz
      )
      LANGUAGE plpgsql VOLATILE SECURITY DEFINER
      SET search_path = pg_catalog, pg_temp
      AS $function$
      DECLARE
        v_session public.authentication_sessions%ROWTYPE;
        v_user public.users%ROWTYPE;
        v_idle_expires_at timestamptz;
      BEGIN
        IF p_session_id IS NULL OR p_authenticated_at IS NULL OR NOT isfinite(p_authenticated_at)
          OR p_unlock_interval IS NULL OR p_unlock_interval < interval '1 second'
          OR p_secret_verifier_digest COLLATE "C" !~ '^[0-9a-f]{64}$' THEN
          RAISE EXCEPTION 'Invalid Session authentication request' USING ERRCODE = '22023';
        END IF;

        SELECT sessions.* INTO STRICT v_session
        FROM public.authentication_sessions AS sessions
        WHERE sessions.id = p_session_id
        FOR UPDATE;
        SELECT users.* INTO STRICT v_user
        FROM public.users AS users
        WHERE users.id = v_session.user_id
        FOR SHARE;

        IF v_session.secret_verifier_digest <> p_secret_verifier_digest
          OR v_session.revoked_at IS NOT NULL
          OR p_authenticated_at >= v_session.idle_expires_at
          OR p_authenticated_at >= v_session.absolute_expires_at
          OR v_user.status <> 'active'
          OR (v_user.locked_at IS NOT NULL AND v_user.locked_at > p_authenticated_at - p_unlock_interval) THEN
          RETURN;
        END IF;

        v_idle_expires_at := LEAST(
          p_authenticated_at + interval '30 minutes',
          v_session.absolute_expires_at
        );
        UPDATE public.authentication_sessions
        SET last_seen_at = p_authenticated_at,
            idle_expires_at = v_idle_expires_at,
            lock_version = lock_version + 1,
            updated_at = GREATEST(p_authenticated_at, updated_at + interval '1 microsecond')
        WHERE id = v_session.id;

        RETURN QUERY SELECT
          v_user.id, v_user.organization_id, v_session.id,
          v_idle_expires_at, v_session.absolute_expires_at;
      EXCEPTION
        WHEN no_data_found THEN
          RETURN;
      END;
      $function$;

      CREATE FUNCTION public.identity_verify_session_csrf(
        p_session_id uuid,
        p_user_id uuid,
        p_csrf_verifier_digest varchar,
        p_verified_at timestamptz,
        p_unlock_interval interval
      ) RETURNS boolean
      LANGUAGE sql STABLE SECURITY DEFINER
      SET search_path = pg_catalog, pg_temp
      AS $function$
        SELECT EXISTS (
          SELECT 1
          FROM public.authentication_sessions AS sessions
          WHERE sessions.id = p_session_id
            AND sessions.user_id = p_user_id
            AND sessions.csrf_verifier_digest = p_csrf_verifier_digest
        );
      $function$;

      CREATE FUNCTION public.identity_revoke_authentication_session(
        p_session_id uuid,
        p_secret_verifier_digest varchar,
        p_revoked_at timestamptz,
        p_reason varchar
      ) RETURNS boolean
      LANGUAGE plpgsql VOLATILE SECURITY DEFINER
      SET search_path = pg_catalog, pg_temp
      AS $function$
      DECLARE
        v_updated integer;
      BEGIN
        IF p_session_id IS NULL OR p_revoked_at IS NULL OR NOT isfinite(p_revoked_at)
          OR p_reason IS NULL OR length(p_reason) NOT BETWEEN 1 AND 100
          OR p_secret_verifier_digest COLLATE "C" !~ '^[0-9a-f]{64}$' THEN
          RAISE EXCEPTION 'Invalid Session revocation request' USING ERRCODE = '22023';
        END IF;

        UPDATE public.authentication_sessions
        SET revoked_at = p_revoked_at,
            revocation_reason = p_reason,
            lock_version = lock_version + 1,
            updated_at = GREATEST(p_revoked_at, updated_at + interval '1 microsecond')
        WHERE id = p_session_id
          AND secret_verifier_digest = p_secret_verifier_digest
          AND revoked_at IS NULL;
        GET DIAGNOSTICS v_updated = ROW_COUNT;
        IF v_updated = 1 THEN
          RETURN true;
        END IF;

        RETURN EXISTS (
          SELECT 1 FROM public.authentication_sessions
          WHERE id = p_session_id
            AND secret_verifier_digest = p_secret_verifier_digest
            AND revoked_at IS NOT NULL
        );
      END;
      $function$;

      CREATE FUNCTION public.identity_revoke_all_authentication_sessions(
        p_user_id uuid,
        p_organization_id uuid,
        p_revoked_at timestamptz,
        p_reason varchar,
        p_invalidation_reference uuid
      ) RETURNS integer
      LANGUAGE plpgsql VOLATILE SECURITY DEFINER
      SET search_path = pg_catalog, pg_temp
      AS $function$
      DECLARE
        v_revoked integer;
      BEGIN
        IF p_user_id IS NULL OR p_organization_id IS NULL OR p_revoked_at IS NULL
          OR NOT isfinite(p_revoked_at) OR p_invalidation_reference IS NULL
          OR p_reason IS NULL OR length(p_reason) NOT BETWEEN 1 AND 100 THEN
          RAISE EXCEPTION 'Invalid all-Session revocation request' USING ERRCODE = '22023';
        END IF;
        IF NOT EXISTS (
          SELECT 1 FROM public.users
          WHERE id = p_user_id AND organization_id = p_organization_id
          FOR SHARE
        ) THEN
          RETURN 0;
        END IF;

        UPDATE public.authentication_sessions
        SET revoked_at = p_revoked_at,
            revocation_reason = p_reason,
            lock_version = lock_version + 1,
            updated_at = GREATEST(p_revoked_at, updated_at + interval '1 microsecond')
        WHERE user_id = p_user_id AND revoked_at IS NULL;
        GET DIAGNOSTICS v_revoked = ROW_COUNT;

        UPDATE public.session_mfa_assurances
        SET invalidated_at = p_revoked_at,
            invalidation_reference = p_invalidation_reference,
            updated_at = GREATEST(p_revoked_at, updated_at + interval '1 microsecond')
        WHERE user_id = p_user_id
          AND organization_id = p_organization_id
          AND invalidated_at IS NULL;

        RETURN v_revoked;
      END;
      $function$;

      REVOKE ALL ON FUNCTION
        #{FUNCTION_SIGNATURES.join(",\n        ")}
        FROM PUBLIC;
    SQL
  end

  def down
    raise ActiveRecord::IrreversibleMigration,
      "the least-privilege Identity authentication authority must not be removed in place"
  end
end
