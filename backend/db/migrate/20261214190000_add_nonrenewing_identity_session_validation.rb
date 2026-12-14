class AddNonrenewingIdentitySessionValidation < ActiveRecord::Migration[8.1]
  FUNCTION_SIGNATURE = "public.identity_validate_session(uuid, varchar)".freeze

  def up
    execute <<~SQL
      CREATE FUNCTION public.identity_validate_session(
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
      BEGIN
        IF p_session_id IS NULL OR p_session_secret IS NULL
          OR length(p_session_secret) NOT BETWEEN 32 AND 128 THEN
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
        WHERE users.id = v_session_user_id;
        IF NOT FOUND THEN
          RETURN;
        END IF;
        SELECT sessions.* INTO v_session
        FROM public.authentication_sessions AS sessions
        WHERE sessions.id = p_session_id AND sessions.user_id = v_user.id;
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

        RETURN QUERY SELECT
          v_user.id,
          v_user.organization_id,
          v_session.id,
          v_session.idle_expires_at,
          v_session.absolute_expires_at;
      END;
      $function$;

      REVOKE ALL ON FUNCTION #{FUNCTION_SIGNATURE} FROM PUBLIC;
    SQL
  end

  def down
    execute <<~SQL
      REVOKE ALL ON FUNCTION #{FUNCTION_SIGNATURE} FROM PUBLIC;
      DROP FUNCTION public.identity_validate_session(uuid, varchar);
    SQL
  end
end
