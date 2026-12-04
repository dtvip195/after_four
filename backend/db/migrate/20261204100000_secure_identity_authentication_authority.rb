class SecureIdentityAuthenticationAuthority < ActiveRecord::Migration[8.1]
  LEGACY_FUNCTION_SIGNATURES = [
    "public.identity_record_authentication_attempt(uuid, boolean, timestamptz, integer)",
    "public.identity_issue_authentication_session(uuid, uuid, varchar, varchar, timestamptz)",
    "public.identity_authenticate_session(uuid, varchar, timestamptz, interval)",
    "public.identity_verify_session_csrf(uuid, uuid, varchar, timestamptz, interval)",
    "public.identity_revoke_authentication_session(uuid, varchar, timestamptz, varchar)",
    "public.identity_revoke_all_authentication_sessions(uuid, uuid, timestamptz, varchar, uuid)"
  ].freeze

  CURRENT_FUNCTION_SIGNATURES = [
    "public.identity_authenticate_credentials(uuid, varchar, varchar)",
    "public.identity_authenticate_session(uuid, varchar)",
    "public.identity_verify_session_csrf(uuid, uuid, varchar, varchar)",
    "public.identity_revoke_authentication_session(uuid, varchar, varchar)",
    "public.identity_revoke_all_authentication_sessions(uuid, varchar, varchar)"
  ].freeze

  def up
    enable_extension "pgcrypto" unless extension_enabled?("pgcrypto")

    execute <<~SQL
      REVOKE ALL ON FUNCTION
        public.crypt(text, text),
        public.digest(bytea, text),
        public.gen_random_bytes(integer)
        FROM PUBLIC;

      REVOKE ALL ON FUNCTION
        #{LEGACY_FUNCTION_SIGNATURES.join(",\n        ")}
        FROM PUBLIC;

      DROP FUNCTION public.identity_record_authentication_attempt(uuid, boolean, timestamptz, integer);
      DROP FUNCTION public.identity_issue_authentication_session(uuid, uuid, varchar, varchar, timestamptz);
      DROP FUNCTION public.identity_authenticate_session(uuid, varchar, timestamptz, interval);
      DROP FUNCTION public.identity_verify_session_csrf(uuid, uuid, varchar, timestamptz, interval);
      DROP FUNCTION public.identity_revoke_authentication_session(uuid, varchar, timestamptz, varchar);
      DROP FUNCTION public.identity_revoke_all_authentication_sessions(uuid, uuid, timestamptz, varchar, uuid);

      CREATE FUNCTION public.identity_authenticate_credentials(
        p_organization_id uuid,
        p_username varchar,
        p_password varchar
      ) RETURNS TABLE(
        user_id uuid,
        organization_id uuid,
        session_id uuid,
        session_secret varchar,
        csrf_token varchar,
        idle_expires_at timestamptz,
        absolute_expires_at timestamptz
      )
      LANGUAGE plpgsql VOLATILE SECURITY DEFINER
      SET search_path = pg_catalog, pg_temp
      AS $function$
      DECLARE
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
        IF p_organization_id IS NOT NULL
          AND p_username IS NOT NULL
          AND length(btrim(p_username)) BETWEEN 1 AND 100 THEN
          SELECT users.* INTO v_user
          FROM public.users AS users
          WHERE users.organization_id = p_organization_id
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
        IF v_user.locked_at IS NOT NULL
          AND v_user.locked_at > v_now - interval '15 minutes' THEN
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
          id, user_id, secret_verifier_digest, csrf_verifier_digest,
          authenticated_at, last_seen_at, idle_expires_at, absolute_expires_at,
          lock_version, created_at, updated_at
        ) VALUES (
          v_session_id,
          v_user.id,
          encode(public.digest(convert_to(v_session_secret, 'UTF8'), 'sha256'), 'hex'),
          encode(public.digest(convert_to(v_csrf_token, 'UTF8'), 'sha256'), 'hex'),
          v_now, v_now, v_idle_expires_at, v_absolute_expires_at, 0, v_now, v_now
        );

        RETURN QUERY SELECT
          v_user.id,
          v_user.organization_id,
          v_session_id,
          v_session_secret,
          v_csrf_token,
          v_idle_expires_at,
          v_absolute_expires_at;
      END;
      $function$;

      CREATE FUNCTION public.identity_authenticate_session(
        p_session_id uuid,
        p_session_secret varchar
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
        v_session_user_id uuid;
        v_session public.authentication_sessions%ROWTYPE;
        v_user public.users%ROWTYPE;
        v_now timestamptz := clock_timestamp();
        v_secret_digest varchar;
        v_idle_expires_at timestamptz;
      BEGIN
        IF p_session_id IS NULL OR p_session_secret IS NULL OR length(p_session_secret) NOT BETWEEN 32 AND 128 THEN
          RETURN;
        END IF;
        v_secret_digest := encode(
          public.digest(convert_to(p_session_secret, 'UTF8'), 'sha256'), 'hex'
        );

        SELECT sessions.user_id INTO v_session_user_id
        FROM public.authentication_sessions AS sessions
        WHERE sessions.id = p_session_id;
        IF NOT FOUND THEN
          RETURN;
        END IF;
        SELECT users.* INTO v_user
        FROM public.users AS users
        WHERE users.id = v_session_user_id
        FOR SHARE;
        IF NOT FOUND THEN
          RETURN;
        END IF;
        SELECT sessions.* INTO v_session
        FROM public.authentication_sessions AS sessions
        WHERE sessions.id = p_session_id AND sessions.user_id = v_user.id
        FOR UPDATE;
        IF NOT FOUND THEN
          RETURN;
        END IF;

        IF v_session.secret_verifier_digest <> v_secret_digest
          OR v_session.revoked_at IS NOT NULL
          OR v_now >= v_session.idle_expires_at
          OR v_now >= v_session.absolute_expires_at
          OR v_user.status <> 'active'
          OR (v_user.locked_at IS NOT NULL AND v_user.locked_at > v_now - interval '15 minutes') THEN
          RETURN;
        END IF;

        v_idle_expires_at := LEAST(v_now + interval '30 minutes', v_session.absolute_expires_at);
        UPDATE public.authentication_sessions
        SET last_seen_at = v_now,
            idle_expires_at = v_idle_expires_at,
            lock_version = lock_version + 1,
            updated_at = GREATEST(v_now, updated_at + interval '1 microsecond')
        WHERE id = v_session.id;

        RETURN QUERY SELECT
          v_user.id,
          v_user.organization_id,
          v_session.id,
          v_idle_expires_at,
          v_session.absolute_expires_at;
      END;
      $function$;

      CREATE FUNCTION public.identity_verify_session_csrf(
        p_session_id uuid,
        p_user_id uuid,
        p_session_secret varchar,
        p_csrf_token varchar
      ) RETURNS boolean
      LANGUAGE plpgsql VOLATILE SECURITY DEFINER
      SET search_path = pg_catalog, pg_temp
      AS $function$
      DECLARE
        v_session_user_id uuid;
        v_session public.authentication_sessions%ROWTYPE;
        v_user public.users%ROWTYPE;
        v_now timestamptz := clock_timestamp();
      BEGIN
        IF p_session_id IS NULL OR p_user_id IS NULL
          OR p_session_secret IS NULL OR length(p_session_secret) NOT BETWEEN 32 AND 128
          OR p_csrf_token IS NULL OR length(p_csrf_token) NOT BETWEEN 32 AND 128 THEN
          RETURN false;
        END IF;
        SELECT sessions.user_id INTO v_session_user_id
        FROM public.authentication_sessions AS sessions
        WHERE sessions.id = p_session_id;
        IF v_session_user_id IS DISTINCT FROM p_user_id THEN
          RETURN false;
        END IF;
        SELECT users.* INTO v_user
        FROM public.users AS users
        WHERE users.id = v_session_user_id
        FOR SHARE;
        IF NOT FOUND THEN
          RETURN false;
        END IF;
        SELECT sessions.* INTO v_session
        FROM public.authentication_sessions AS sessions
        WHERE sessions.id = p_session_id AND sessions.user_id = v_user.id
        FOR SHARE;
        IF NOT FOUND THEN
          RETURN false;
        END IF;

        RETURN v_session.secret_verifier_digest = encode(
            public.digest(convert_to(p_session_secret, 'UTF8'), 'sha256'), 'hex'
          )
          AND v_session.csrf_verifier_digest = encode(
            public.digest(convert_to(p_csrf_token, 'UTF8'), 'sha256'), 'hex'
          )
          AND v_session.revoked_at IS NULL
          AND v_now < v_session.idle_expires_at
          AND v_now < v_session.absolute_expires_at
          AND v_user.status = 'active'
          AND (v_user.locked_at IS NULL OR v_user.locked_at <= v_now - interval '15 minutes');
      END;
      $function$;

      CREATE FUNCTION public.identity_revoke_authentication_session(
        p_session_id uuid,
        p_session_secret varchar,
        p_reason varchar
      ) RETURNS boolean
      LANGUAGE plpgsql VOLATILE SECURITY DEFINER
      SET search_path = pg_catalog, pg_temp
      AS $function$
      DECLARE
        v_now timestamptz := clock_timestamp();
        v_updated integer;
        v_secret_digest varchar;
      BEGIN
        IF p_session_id IS NULL OR p_session_secret IS NULL
          OR length(p_session_secret) NOT BETWEEN 32 AND 128
          OR p_reason IS NULL OR length(p_reason) NOT BETWEEN 1 AND 100 THEN
          RETURN false;
        END IF;
        v_secret_digest := encode(
          public.digest(convert_to(p_session_secret, 'UTF8'), 'sha256'), 'hex'
        );
        UPDATE public.authentication_sessions
        SET revoked_at = v_now,
            revocation_reason = p_reason,
            lock_version = lock_version + 1,
            updated_at = GREATEST(v_now, updated_at + interval '1 microsecond')
        WHERE id = p_session_id
          AND secret_verifier_digest = v_secret_digest
          AND revoked_at IS NULL;
        GET DIAGNOSTICS v_updated = ROW_COUNT;
        IF v_updated = 1 THEN
          RETURN true;
        END IF;
        RETURN EXISTS (
          SELECT 1 FROM public.authentication_sessions
          WHERE id = p_session_id
            AND secret_verifier_digest = v_secret_digest
            AND revoked_at IS NOT NULL
        );
      END;
      $function$;

      CREATE FUNCTION public.identity_revoke_all_authentication_sessions(
        p_session_id uuid,
        p_session_secret varchar,
        p_reason varchar
      ) RETURNS integer
      LANGUAGE plpgsql VOLATILE SECURITY DEFINER
      SET search_path = pg_catalog, pg_temp
      AS $function$
      DECLARE
        v_user_id uuid;
        v_user public.users%ROWTYPE;
        v_session public.authentication_sessions%ROWTYPE;
        v_now timestamptz := clock_timestamp();
        v_revoked integer;
        v_invalidation_reference uuid := public.gen_random_uuid();
      BEGIN
        IF p_session_id IS NULL OR p_session_secret IS NULL
          OR length(p_session_secret) NOT BETWEEN 32 AND 128
          OR p_reason IS NULL OR length(p_reason) NOT BETWEEN 1 AND 100 THEN
          RETURN 0;
        END IF;
        SELECT sessions.user_id INTO v_user_id
        FROM public.authentication_sessions AS sessions
        WHERE sessions.id = p_session_id;
        IF NOT FOUND THEN
          RETURN 0;
        END IF;
        SELECT users.* INTO v_user
        FROM public.users AS users
        WHERE users.id = v_user_id
        FOR SHARE;
        IF NOT FOUND OR v_user.status <> 'active' THEN
          RETURN 0;
        END IF;
        SELECT sessions.* INTO v_session
        FROM public.authentication_sessions AS sessions
        WHERE sessions.id = p_session_id AND sessions.user_id = v_user.id
        FOR UPDATE;
        IF NOT FOUND
          OR v_session.revoked_at IS NOT NULL
          OR v_now >= v_session.idle_expires_at
          OR v_now >= v_session.absolute_expires_at
          OR v_session.secret_verifier_digest <> encode(
            public.digest(convert_to(p_session_secret, 'UTF8'), 'sha256'), 'hex'
          ) THEN
          RETURN 0;
        END IF;

        UPDATE public.authentication_sessions
        SET revoked_at = v_now,
            revocation_reason = p_reason,
            lock_version = lock_version + 1,
            updated_at = GREATEST(v_now, updated_at + interval '1 microsecond')
        WHERE user_id = v_user.id AND revoked_at IS NULL;
        GET DIAGNOSTICS v_revoked = ROW_COUNT;

        UPDATE public.session_mfa_assurances
        SET invalidated_at = v_now,
            invalidation_reference = v_invalidation_reference,
            updated_at = GREATEST(v_now, updated_at + interval '1 microsecond')
        WHERE user_id = v_user.id
          AND organization_id = v_user.organization_id
          AND invalidated_at IS NULL;

        RETURN v_revoked;
      END;
      $function$;

      REVOKE ALL ON FUNCTION
        #{CURRENT_FUNCTION_SIGNATURES.join(",\n        ")}
        FROM PUBLIC;
    SQL
  end

  def down
    raise ActiveRecord::IrreversibleMigration,
      "caller-asserted authentication authority cannot be restored safely in place"
  end
end
