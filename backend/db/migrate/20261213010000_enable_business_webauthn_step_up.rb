class EnableBusinessWebauthnStepUp < ActiveRecord::Migration[8.1]
  def up
    create_table :business_webauthn_accounts, id: false do |t|
      t.uuid :user_id, null: false, primary_key: true
      t.string :user_handle, null: false, limit: 128
      t.timestamps
    end
    add_foreign_key :business_webauthn_accounts, :users, on_delete: :restrict
    add_index :business_webauthn_accounts, :user_handle, unique: true,
      name: "uq_business_webauthn_accounts_handle"

    create_table :business_webauthn_credentials, id: :uuid do |t|
      t.uuid :user_id, null: false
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
    add_foreign_key :business_webauthn_credentials, :users, on_delete: :restrict
    add_index :business_webauthn_credentials, :credential_id, unique: true,
      name: "uq_business_webauthn_credentials_external_id"
    add_index :business_webauthn_credentials, [ :user_id, :revoked_at ],
      name: "ix_business_webauthn_credentials_active"
    add_check_constraint :business_webauthn_credentials, "sign_count >= 0",
      name: "business_webauthn_credentials_sign_count_nonnegative"
    add_check_constraint :business_webauthn_credentials,
      "jsonb_typeof(transports) = 'array' AND jsonb_array_length(transports) <= 8",
      name: "business_webauthn_credentials_transports_array"
    add_check_constraint :business_webauthn_credentials,
      "(revoked_at IS NULL) = (revocation_reason IS NULL)",
      name: "business_webauthn_credentials_revocation_pair"

    create_table :business_webauthn_ceremonies, id: :uuid do |t|
      t.uuid :user_id, null: false
      t.uuid :session_id
      t.uuid :organization_id, null: false
      t.uuid :branch_id
      t.string :purpose, null: false, limit: 32
      t.string :action_code, limit: 120
      t.string :resource_type, limit: 80
      t.string :resource_reference, limit: 160
      t.string :approval_decision, limit: 80
      t.string :intent_digest, limit: 64
      t.text :challenge, null: false
      t.datetime :expires_at, null: false
      t.datetime :verification_started_at
      t.datetime :consumed_at
      t.string :outcome, limit: 24
      t.timestamps
    end
    add_foreign_key :business_webauthn_ceremonies, :users, on_delete: :restrict
    add_foreign_key :business_webauthn_ceremonies, :authentication_sessions,
      column: :session_id, on_delete: :restrict
    add_foreign_key :business_webauthn_ceremonies, :organizations, on_delete: :restrict
    add_foreign_key :business_webauthn_ceremonies, :branches, on_delete: :restrict
    add_index :business_webauthn_ceremonies,
      [ :user_id, :session_id, :purpose, :expires_at ],
      name: "ix_business_webauthn_ceremonies_lookup"
    add_check_constraint :business_webauthn_ceremonies,
      "purpose IN ('registration', 'authentication', 'session_mfa', 'action_step_up')",
      name: "business_webauthn_ceremonies_purpose_allowed"
    add_check_constraint :business_webauthn_ceremonies,
      "(purpose = 'authentication') = (session_id IS NULL)",
      name: "business_webauthn_ceremonies_session_scope"
    add_check_constraint :business_webauthn_ceremonies,
      "(purpose = 'action_step_up') = (action_code IS NOT NULL AND resource_type IS NOT NULL " \
      "AND resource_reference IS NOT NULL AND approval_decision IS NOT NULL AND intent_digest IS NOT NULL)",
      name: "business_webauthn_ceremonies_action_binding"
    add_check_constraint :business_webauthn_ceremonies,
      "intent_digest IS NULL OR intent_digest ~ '^[0-9a-f]{64}$'",
      name: "business_webauthn_ceremonies_digest_format"
    add_check_constraint :business_webauthn_ceremonies,
      "consumed_at IS NULL OR consumed_at >= created_at",
      name: "business_webauthn_ceremonies_consumption_order"

    create_table :business_action_assurances, id: :uuid do |t|
      t.uuid :ceremony_id, null: false
      t.uuid :credential_id, null: false
      t.uuid :user_id, null: false
      t.uuid :session_id, null: false
      t.uuid :organization_id, null: false
      t.uuid :branch_id, null: false
      t.string :action_code, null: false, limit: 120
      t.string :resource_type, null: false, limit: 80
      t.string :resource_reference, null: false, limit: 160
      t.string :approval_decision, null: false, limit: 80
      t.string :intent_digest, null: false, limit: 64
      t.datetime :verified_at, null: false
      t.datetime :expires_at, null: false
      t.datetime :consumed_at
      t.uuid :consumption_reference
      t.timestamps
    end
    add_foreign_key :business_action_assurances, :business_webauthn_ceremonies,
      column: :ceremony_id, on_delete: :restrict
    add_foreign_key :business_action_assurances, :business_webauthn_credentials,
      column: :credential_id, on_delete: :restrict
    add_foreign_key :business_action_assurances, :users, on_delete: :restrict
    add_foreign_key :business_action_assurances, :authentication_sessions,
      column: :session_id, on_delete: :restrict
    add_foreign_key :business_action_assurances, :organizations, on_delete: :restrict
    add_foreign_key :business_action_assurances, :branches, on_delete: :restrict
    add_index :business_action_assurances, :ceremony_id, unique: true,
      name: "uq_business_action_assurances_ceremony"
    add_index :business_action_assurances,
      [ :session_id, :action_code, :branch_id, :expires_at ],
      name: "ix_business_action_assurances_lookup"
    add_check_constraint :business_action_assurances,
      "intent_digest ~ '^[0-9a-f]{64}$'",
      name: "business_action_assurances_digest_format"
    add_check_constraint :business_action_assurances, "expires_at > verified_at",
      name: "business_action_assurances_positive_window"
    add_check_constraint :business_action_assurances,
      "(consumed_at IS NULL) = (consumption_reference IS NULL)",
      name: "business_action_assurances_consumption_pair"
    add_check_constraint :business_action_assurances,
      "consumed_at IS NULL OR consumed_at >= verified_at",
      name: "business_action_assurances_consumption_order"

    create_table :business_authentication_events, id: :uuid do |t|
      t.uuid :user_id, null: false
      t.uuid :session_id
      t.uuid :organization_id, null: false
      t.uuid :branch_id
      t.string :action, null: false, limit: 120
      t.string :target_type, null: false, limit: 80
      t.string :target_reference, null: false, limit: 160
      t.string :outcome, null: false, limit: 24
      t.jsonb :metadata, null: false, default: {}
      t.datetime :occurred_at, null: false
      t.datetime :created_at, null: false
    end
    add_foreign_key :business_authentication_events, :users, on_delete: :restrict
    add_foreign_key :business_authentication_events, :authentication_sessions,
      column: :session_id, on_delete: :restrict
    add_foreign_key :business_authentication_events, :organizations, on_delete: :restrict
    add_foreign_key :business_authentication_events, :branches, on_delete: :restrict
    add_index :business_authentication_events, [ :organization_id, :occurred_at ],
      name: "ix_business_authentication_events_timeline"
    add_check_constraint :business_authentication_events,
      "outcome IN ('succeeded', 'failed', 'denied', 'consumed', 'revoked')",
      name: "business_authentication_events_outcome_allowed"

    install_history_protection
    install_webauthn_session_issuer
    install_webauthn_authority
  end

  def down
    raise ActiveRecord::IrreversibleMigration,
      "business WebAuthn credentials and consumed action evidence are retained security history"
  end

  private

  def install_history_protection
    execute <<~SQL
      CREATE FUNCTION public.identity_protect_business_authentication_history()
      RETURNS trigger
      LANGUAGE plpgsql
      SECURITY INVOKER
      SET search_path = pg_catalog, public
      AS $function$
      BEGIN
        IF TG_OP = 'DELETE' OR TG_OP = 'TRUNCATE' THEN
          RAISE EXCEPTION USING ERRCODE = 'IBA01', MESSAGE = 'business authentication history is immutable';
        END IF;
        IF TG_TABLE_NAME = 'business_action_assurances' AND TG_OP = 'UPDATE' THEN
          IF ROW(NEW.id, NEW.ceremony_id, NEW.credential_id, NEW.user_id, NEW.session_id,
                 NEW.organization_id, NEW.branch_id, NEW.action_code, NEW.resource_type,
                 NEW.resource_reference, NEW.approval_decision, NEW.intent_digest,
                 NEW.verified_at, NEW.expires_at, NEW.created_at)
             IS DISTINCT FROM
             ROW(OLD.id, OLD.ceremony_id, OLD.credential_id, OLD.user_id, OLD.session_id,
                 OLD.organization_id, OLD.branch_id, OLD.action_code, OLD.resource_type,
                 OLD.resource_reference, OLD.approval_decision, OLD.intent_digest,
                 OLD.verified_at, OLD.expires_at, OLD.created_at)
             OR OLD.consumed_at IS NOT NULL OR NEW.consumed_at IS NULL
             OR NEW.consumption_reference IS NULL OR NEW.updated_at <= OLD.updated_at THEN
            RAISE EXCEPTION USING ERRCODE = 'IBA02', MESSAGE = 'invalid business action assurance transition';
          END IF;
        ELSIF TG_TABLE_NAME = 'business_authentication_events' AND TG_OP = 'UPDATE' THEN
          RAISE EXCEPTION USING ERRCODE = 'IBA03', MESSAGE = 'business authentication event is immutable';
        END IF;
        RETURN NEW;
      END
      $function$;

      CREATE TRIGGER business_action_assurances_protect_history
      BEFORE UPDATE OR DELETE ON public.business_action_assurances
      FOR EACH ROW EXECUTE FUNCTION public.identity_protect_business_authentication_history();
      CREATE TRIGGER business_action_assurances_reject_truncate
      BEFORE TRUNCATE ON public.business_action_assurances
      FOR EACH STATEMENT EXECUTE FUNCTION public.identity_protect_business_authentication_history();
      CREATE TRIGGER business_authentication_events_protect_history
      BEFORE UPDATE OR DELETE ON public.business_authentication_events
      FOR EACH ROW EXECUTE FUNCTION public.identity_protect_business_authentication_history();
      CREATE TRIGGER business_authentication_events_reject_truncate
      BEFORE TRUNCATE ON public.business_authentication_events
      FOR EACH STATEMENT EXECUTE FUNCTION public.identity_protect_business_authentication_history();

      REVOKE ALL ON FUNCTION public.identity_protect_business_authentication_history() FROM PUBLIC;
    SQL
  end

  def install_webauthn_session_issuer
    execute <<~SQL
      CREATE FUNCTION public.identity_issue_webauthn_session(
        p_user_id uuid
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
        v_now timestamptz := clock_timestamp();
        v_session_id uuid;
        v_session_secret varchar;
        v_csrf_token varchar;
        v_idle_expires_at timestamptz;
        v_absolute_expires_at timestamptz;
      BEGIN
        SELECT users.* INTO v_user
        FROM public.users AS users
        WHERE users.id = p_user_id
        FOR SHARE;
        IF NOT FOUND OR v_user.status <> 'active'
          OR (v_user.locked_at IS NOT NULL AND v_user.locked_at > v_now - interval '15 minutes') THEN
          RETURN;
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
          v_session_id, v_user.id,
          encode(public.digest(convert_to(v_session_secret, 'UTF8'), 'sha256'), 'hex'),
          encode(public.digest(convert_to(v_csrf_token, 'UTF8'), 'sha256'), 'hex'),
          v_now, v_now, v_idle_expires_at, v_absolute_expires_at, 0, v_now, v_now
        );

        RETURN QUERY SELECT v_user.id, v_user.organization_id, v_session_id,
          v_session_secret, v_csrf_token, v_idle_expires_at, v_absolute_expires_at;
      END;
      $function$;

      REVOKE ALL ON FUNCTION public.identity_issue_webauthn_session(uuid) FROM PUBLIC;
    SQL
  end

  def install_webauthn_authority
    execute <<~SQL
      CREATE FUNCTION public.identity_business_webauthn_authentication_context(
        p_organization_id uuid,
        p_username varchar,
        p_branch_id uuid
      ) RETURNS TABLE(
        user_id uuid,
        organization_id uuid,
        username varchar,
        role_code varchar,
        credential_ids jsonb
      )
      LANGUAGE plpgsql VOLATILE SECURITY DEFINER
      SET search_path = pg_catalog, pg_temp
      AS $function$
      DECLARE
        v_user public.users%ROWTYPE;
        v_role_code varchar;
        v_now timestamptz := clock_timestamp();
        v_credential_ids jsonb;
      BEGIN
        SELECT users.* INTO v_user
          FROM public.users AS users
         WHERE users.organization_id = p_organization_id
           AND lower(users.username) = lower(btrim(p_username))
           AND users.status = 'active'
         LIMIT 1;
        IF NOT FOUND OR NOT EXISTS (
          SELECT 1 FROM public.branches AS branches
           WHERE branches.id = p_branch_id
             AND branches.organization_id = v_user.organization_id
             AND branches.platform_status = 'active'
        ) THEN
          RETURN;
        END IF;

        SELECT roles.role_code INTO v_role_code
          FROM public.role_assignments AS roles
         WHERE roles.user_id = v_user.id
           AND roles.organization_id = v_user.organization_id
           AND roles.terminated_at IS NULL
           AND roles.effective_from <= v_now
           AND (roles.effective_until IS NULL OR roles.effective_until > v_now)
           AND ((roles.role_code = 'owner' AND roles.branch_id IS NULL)
             OR (roles.role_code IN ('branch_manager', 'staff') AND roles.branch_id = p_branch_id))
         ORDER BY CASE roles.role_code WHEN 'owner' THEN 0 WHEN 'branch_manager' THEN 1 ELSE 2 END
         LIMIT 1;
        IF v_role_code IS NULL THEN
          RETURN;
        END IF;

        SELECT COALESCE(jsonb_agg(credentials.credential_id ORDER BY credentials.id), '[]'::jsonb)
          INTO v_credential_ids
          FROM public.business_webauthn_credentials AS credentials
         WHERE credentials.user_id = v_user.id
           AND credentials.revoked_at IS NULL;
        IF jsonb_array_length(v_credential_ids) = 0 THEN
          RETURN;
        END IF;

        RETURN QUERY SELECT v_user.id, v_user.organization_id, v_user.username,
          v_role_code, v_credential_ids;
      END
      $function$;

      CREATE FUNCTION public.identity_business_webauthn_authenticated_context(
        p_user_id uuid,
        p_session_id uuid,
        p_branch_id uuid,
        p_mode varchar,
        p_new_user_handle varchar DEFAULT NULL
      ) RETURNS TABLE(
        user_id uuid,
        organization_id uuid,
        username varchar,
        role_code varchar,
        user_handle varchar,
        credential_ids jsonb
      )
      LANGUAGE plpgsql VOLATILE SECURITY DEFINER
      SET search_path = pg_catalog, pg_temp
      AS $function$
      DECLARE
        v_user public.users%ROWTYPE;
        v_session public.authentication_sessions%ROWTYPE;
        v_role_code varchar;
        v_user_handle varchar;
        v_now timestamptz := clock_timestamp();
        v_credential_ids jsonb;
        v_has_mfa boolean;
      BEGIN
        IF p_mode NOT IN ('registration', 'session_mfa', 'action_step_up') THEN
          RETURN;
        END IF;

        SELECT users.* INTO v_user
          FROM public.users AS users
         WHERE users.id = p_user_id
           AND users.status = 'active';
        SELECT sessions.* INTO v_session
          FROM public.authentication_sessions AS sessions
         WHERE sessions.id = p_session_id
           AND sessions.user_id = p_user_id
           AND sessions.revoked_at IS NULL
           AND sessions.idle_expires_at > v_now
           AND sessions.absolute_expires_at > v_now;
        IF v_user.id IS NULL OR v_session.id IS NULL OR NOT EXISTS (
          SELECT 1 FROM public.branches AS branches
           WHERE branches.id = p_branch_id
             AND branches.organization_id = v_user.organization_id
             AND branches.platform_status = 'active'
        ) THEN
          RETURN;
        END IF;

        SELECT roles.role_code INTO v_role_code
          FROM public.role_assignments AS roles
         WHERE roles.user_id = v_user.id
           AND roles.organization_id = v_user.organization_id
           AND roles.terminated_at IS NULL
           AND roles.effective_from <= v_now
           AND (roles.effective_until IS NULL OR roles.effective_until > v_now)
           AND ((roles.role_code = 'owner' AND roles.branch_id IS NULL)
             OR (roles.role_code IN ('branch_manager', 'staff') AND roles.branch_id = p_branch_id))
         ORDER BY CASE roles.role_code WHEN 'owner' THEN 0 WHEN 'branch_manager' THEN 1 ELSE 2 END
         LIMIT 1;
        IF v_role_code IS NULL THEN
          RETURN;
        END IF;

        SELECT COALESCE(jsonb_agg(credentials.credential_id ORDER BY credentials.id), '[]'::jsonb)
          INTO v_credential_ids
          FROM public.business_webauthn_credentials AS credentials
         WHERE credentials.user_id = v_user.id
           AND credentials.revoked_at IS NULL;
        SELECT EXISTS (
          SELECT 1 FROM public.session_mfa_assurances AS assurances
           WHERE assurances.user_id = v_user.id
             AND assurances.session_id = v_session.id
             AND assurances.organization_id = v_user.organization_id
             AND assurances.action_code = 'identity.session.mfa'
             AND assurances.branch_id IS NOT DISTINCT FROM
               CASE WHEN v_role_code = 'owner' THEN NULL::uuid ELSE p_branch_id END
             AND assurances.invalidated_at IS NULL
             AND assurances.verified_at <= v_now
             AND assurances.expires_at > v_now
        ) INTO v_has_mfa;

        IF p_mode = 'registration' THEN
          IF jsonb_array_length(v_credential_ids) > 0 AND NOT v_has_mfa THEN
            RETURN;
          END IF;
          IF jsonb_array_length(v_credential_ids) = 0
             AND v_session.authenticated_at < v_now - interval '10 minutes' THEN
            RETURN;
          END IF;
          IF p_new_user_handle IS NULL OR length(p_new_user_handle) NOT BETWEEN 16 AND 128 THEN
            RETURN;
          END IF;
          INSERT INTO public.business_webauthn_accounts (
            user_id, user_handle, created_at, updated_at
          ) VALUES (v_user.id, p_new_user_handle, v_now, v_now)
          ON CONFLICT ON CONSTRAINT business_webauthn_accounts_pkey DO NOTHING;
        ELSIF jsonb_array_length(v_credential_ids) = 0 THEN
          RETURN;
        ELSIF p_mode = 'action_step_up' AND NOT v_has_mfa THEN
          RETURN;
        END IF;

        SELECT accounts.user_handle INTO v_user_handle
          FROM public.business_webauthn_accounts AS accounts
         WHERE accounts.user_id = v_user.id;
        RETURN QUERY SELECT v_user.id, v_user.organization_id, v_user.username,
          v_role_code, v_user_handle, v_credential_ids;
      END
      $function$;

      CREATE FUNCTION public.identity_business_webauthn_create_ceremony(
        p_user_id uuid,
        p_session_id uuid,
        p_branch_id uuid,
        p_purpose varchar,
        p_action_code varchar,
        p_resource_type varchar,
        p_resource_reference varchar,
        p_approval_decision varchar,
        p_intent_digest varchar,
        p_challenge text,
        p_expires_at timestamptz
      ) RETURNS uuid
      LANGUAGE plpgsql VOLATILE SECURITY DEFINER
      SET search_path = pg_catalog, pg_temp
      AS $function$
      DECLARE
        v_user public.users%ROWTYPE;
        v_session public.authentication_sessions%ROWTYPE;
        v_role_code varchar;
        v_id uuid := public.gen_random_uuid();
        v_now timestamptz := clock_timestamp();
        v_active_credentials integer;
        v_has_mfa boolean;
      BEGIN
        IF p_purpose NOT IN ('registration', 'authentication', 'session_mfa', 'action_step_up')
           OR p_challenge IS NULL OR length(p_challenge) NOT BETWEEN 16 AND 4096
           OR p_expires_at <= v_now OR p_expires_at > v_now + interval '5 minutes' THEN
          RETURN NULL;
        END IF;
        IF (p_purpose = 'action_step_up') IS DISTINCT FROM
          (p_action_code IS NOT NULL AND p_resource_type IS NOT NULL
           AND p_resource_reference IS NOT NULL AND p_approval_decision IS NOT NULL
           AND p_intent_digest ~ '^[0-9a-f]{64}$') THEN
          RETURN NULL;
        END IF;

        SELECT users.* INTO v_user FROM public.users AS users
         WHERE users.id = p_user_id AND users.status = 'active';
        IF v_user.id IS NULL OR NOT EXISTS (
          SELECT 1 FROM public.branches AS branches
           WHERE branches.id = p_branch_id
             AND branches.organization_id = v_user.organization_id
             AND branches.platform_status = 'active'
        ) THEN
          RETURN NULL;
        END IF;
        SELECT roles.role_code INTO v_role_code
          FROM public.role_assignments AS roles
         WHERE roles.user_id = v_user.id
           AND roles.organization_id = v_user.organization_id
           AND roles.terminated_at IS NULL
           AND roles.effective_from <= v_now
           AND (roles.effective_until IS NULL OR roles.effective_until > v_now)
           AND ((roles.role_code = 'owner' AND roles.branch_id IS NULL)
             OR (roles.role_code IN ('branch_manager', 'staff') AND roles.branch_id = p_branch_id))
         ORDER BY CASE roles.role_code WHEN 'owner' THEN 0 WHEN 'branch_manager' THEN 1 ELSE 2 END
         LIMIT 1;
        IF v_role_code IS NULL THEN
          RETURN NULL;
        END IF;

        SELECT count(*) INTO v_active_credentials
          FROM public.business_webauthn_credentials AS credentials
         WHERE credentials.user_id = v_user.id AND credentials.revoked_at IS NULL;
        IF p_purpose = 'authentication' THEN
          IF p_session_id IS NOT NULL OR v_active_credentials = 0 THEN
            RETURN NULL;
          END IF;
        ELSE
          SELECT sessions.* INTO v_session
            FROM public.authentication_sessions AS sessions
           WHERE sessions.id = p_session_id
             AND sessions.user_id = v_user.id
             AND sessions.revoked_at IS NULL
             AND sessions.idle_expires_at > v_now
             AND sessions.absolute_expires_at > v_now;
          IF v_session.id IS NULL THEN
            RETURN NULL;
          END IF;
          SELECT EXISTS (
            SELECT 1 FROM public.session_mfa_assurances AS assurances
             WHERE assurances.user_id = v_user.id
               AND assurances.session_id = v_session.id
               AND assurances.organization_id = v_user.organization_id
               AND assurances.action_code = 'identity.session.mfa'
               AND assurances.branch_id IS NOT DISTINCT FROM
                 CASE WHEN v_role_code = 'owner' THEN NULL::uuid ELSE p_branch_id END
               AND assurances.invalidated_at IS NULL
               AND assurances.verified_at <= v_now
               AND assurances.expires_at > v_now
          ) INTO v_has_mfa;
          IF p_purpose = 'registration' AND
             ((v_active_credentials > 0 AND NOT v_has_mfa)
              OR (v_active_credentials = 0 AND v_session.authenticated_at < v_now - interval '10 minutes')) THEN
            RETURN NULL;
          END IF;
          IF p_purpose IN ('session_mfa', 'action_step_up') AND v_active_credentials = 0 THEN
            RETURN NULL;
          END IF;
          IF p_purpose = 'action_step_up' AND NOT v_has_mfa THEN
            RETURN NULL;
          END IF;
        END IF;

        INSERT INTO public.business_webauthn_ceremonies (
          id, user_id, session_id, organization_id, branch_id, purpose, action_code,
          resource_type, resource_reference, approval_decision, intent_digest,
          challenge, expires_at, created_at, updated_at
        ) VALUES (
          v_id, v_user.id, p_session_id, v_user.organization_id, p_branch_id, p_purpose,
          p_action_code, p_resource_type, p_resource_reference, p_approval_decision,
          p_intent_digest, p_challenge, p_expires_at, v_now, v_now
        );
        RETURN v_id;
      END
      $function$;

      CREATE FUNCTION public.identity_business_webauthn_claim_ceremony(
        p_ceremony_id uuid,
        p_purpose varchar,
        p_user_id uuid DEFAULT NULL,
        p_session_id uuid DEFAULT NULL,
        p_branch_id uuid DEFAULT NULL
      ) RETURNS TABLE(
        ceremony_id uuid,
        user_id uuid,
        session_id uuid,
        organization_id uuid,
        branch_id uuid,
        purpose varchar,
        action_code varchar,
        resource_type varchar,
        resource_reference varchar,
        approval_decision varchar,
        intent_digest varchar,
        challenge text
      )
      LANGUAGE plpgsql VOLATILE SECURITY DEFINER
      SET search_path = pg_catalog, pg_temp
      AS $function$
      DECLARE
        v_now timestamptz := clock_timestamp();
      BEGIN
        RETURN QUERY
        UPDATE public.business_webauthn_ceremonies AS ceremonies
           SET consumed_at = v_now,
               verification_started_at = v_now,
               outcome = 'attempted',
               updated_at = v_now
         WHERE ceremonies.id = p_ceremony_id
           AND ceremonies.purpose = p_purpose
           AND (p_user_id IS NULL OR ceremonies.user_id = p_user_id)
           AND (p_session_id IS NULL OR ceremonies.session_id = p_session_id)
           AND (p_branch_id IS NULL OR ceremonies.branch_id = p_branch_id)
           AND ceremonies.consumed_at IS NULL
           AND ceremonies.expires_at > v_now
        RETURNING ceremonies.id, ceremonies.user_id, ceremonies.session_id,
          ceremonies.organization_id, ceremonies.branch_id, ceremonies.purpose,
          ceremonies.action_code, ceremonies.resource_type, ceremonies.resource_reference,
          ceremonies.approval_decision, ceremonies.intent_digest, ceremonies.challenge;
      END
      $function$;

      CREATE FUNCTION public.identity_business_webauthn_credential(
        p_ceremony_id uuid,
        p_credential_id varchar
      ) RETURNS TABLE(
        credential_record_id uuid,
        external_credential_id varchar,
        public_key text,
        sign_count bigint
      )
      LANGUAGE sql STABLE SECURITY DEFINER
      SET search_path = pg_catalog, pg_temp
      AS $function$
        SELECT credentials.id, credentials.credential_id, credentials.public_key,
          credentials.sign_count
          FROM public.business_webauthn_ceremonies AS ceremonies
          JOIN public.business_webauthn_credentials AS credentials
            ON credentials.user_id = ceremonies.user_id
         WHERE ceremonies.id = p_ceremony_id
           AND ceremonies.outcome = 'attempted'
           AND credentials.credential_id = p_credential_id
           AND credentials.revoked_at IS NULL
         LIMIT 1
      $function$;

      CREATE FUNCTION public.identity_business_webauthn_complete(
        p_ceremony_id uuid,
        p_operation varchar,
        p_credential_record_id uuid,
        p_external_credential_id varchar,
        p_public_key text,
        p_sign_count bigint,
        p_nickname varchar,
        p_authenticator_attachment varchar,
        p_transports jsonb,
        p_backup_eligible boolean,
        p_backed_up boolean
      ) RETURNS TABLE(
        credential_record_id uuid,
        assurance_id uuid,
        user_id uuid,
        organization_id uuid,
        session_id uuid,
        session_secret varchar,
        csrf_token varchar,
        expires_at timestamptz
      )
      LANGUAGE plpgsql VOLATILE SECURITY DEFINER
      SET search_path = pg_catalog, pg_temp
      AS $function$
      DECLARE
        v_ceremony public.business_webauthn_ceremonies%ROWTYPE;
        v_credential public.business_webauthn_credentials%ROWTYPE;
        v_session public.authentication_sessions%ROWTYPE;
        v_issued record;
        v_role_code varchar;
        v_branch_scope uuid;
        v_assurance_id uuid;
        v_session_id uuid;
        v_session_secret varchar;
        v_csrf_token varchar;
        v_expires_at timestamptz;
        v_now timestamptz := clock_timestamp();
      BEGIN
        SELECT ceremonies.* INTO v_ceremony
          FROM public.business_webauthn_ceremonies AS ceremonies
         WHERE ceremonies.id = p_ceremony_id
           AND ceremonies.outcome = 'attempted'
           AND ceremonies.consumed_at IS NOT NULL
         FOR UPDATE;
        IF v_ceremony.id IS NULL OR p_operation <> v_ceremony.purpose
           OR p_sign_count < 0 THEN
          RETURN;
        END IF;

        IF p_operation = 'registration' THEN
          IF p_credential_record_id IS NULL OR p_external_credential_id IS NULL
             OR p_public_key IS NULL OR p_nickname IS NULL
             OR length(p_nickname) NOT BETWEEN 1 AND 120
             OR jsonb_typeof(p_transports) <> 'array'
             OR jsonb_array_length(p_transports) > 8 THEN
            RETURN;
          END IF;
          INSERT INTO public.business_webauthn_credentials (
            id, user_id, credential_id, public_key, sign_count, nickname,
            authenticator_attachment, transports, backup_eligible, backed_up,
            lock_version, created_at, updated_at
          ) VALUES (
            p_credential_record_id, v_ceremony.user_id, p_external_credential_id,
            p_public_key, p_sign_count, p_nickname, p_authenticator_attachment,
            p_transports, p_backup_eligible, p_backed_up, 0, v_now, v_now
          );
          SELECT credentials.* INTO v_credential
            FROM public.business_webauthn_credentials AS credentials
           WHERE credentials.id = p_credential_record_id;
        ELSE
          SELECT credentials.* INTO v_credential
            FROM public.business_webauthn_credentials AS credentials
           WHERE credentials.id = p_credential_record_id
             AND credentials.user_id = v_ceremony.user_id
             AND credentials.revoked_at IS NULL
           FOR UPDATE;
          IF v_credential.id IS NULL THEN
            RETURN;
          END IF;
          UPDATE public.business_webauthn_credentials AS credentials
             SET sign_count = p_sign_count,
                 backed_up = p_backed_up,
                 last_used_at = v_now,
                 lock_version = credentials.lock_version + 1,
                 updated_at = v_now
           WHERE credentials.id = v_credential.id;
        END IF;

        SELECT roles.role_code INTO v_role_code
          FROM public.role_assignments AS roles
         WHERE roles.user_id = v_ceremony.user_id
           AND roles.organization_id = v_ceremony.organization_id
           AND roles.terminated_at IS NULL
           AND roles.effective_from <= v_now
           AND (roles.effective_until IS NULL OR roles.effective_until > v_now)
           AND ((roles.role_code = 'owner' AND roles.branch_id IS NULL)
             OR (roles.role_code IN ('branch_manager', 'staff')
               AND roles.branch_id = v_ceremony.branch_id))
         ORDER BY CASE roles.role_code WHEN 'owner' THEN 0 WHEN 'branch_manager' THEN 1 ELSE 2 END
         LIMIT 1;
        IF v_role_code IS NULL THEN
          RAISE EXCEPTION USING ERRCODE = 'IBW01', MESSAGE = 'business role is no longer effective';
        END IF;
        v_branch_scope := CASE WHEN v_role_code = 'owner' THEN NULL::uuid ELSE v_ceremony.branch_id END;

        IF p_operation = 'authentication' THEN
          SELECT * INTO v_issued
            FROM public.identity_issue_webauthn_session(v_ceremony.user_id);
          IF v_issued.session_id IS NULL THEN
            RAISE EXCEPTION USING ERRCODE = 'IBW02', MESSAGE = 'WebAuthn session issue failed';
          END IF;
          v_session_id := v_issued.session_id;
          v_session_secret := v_issued.session_secret;
          v_csrf_token := v_issued.csrf_token;
          v_expires_at := LEAST(v_now + interval '30 minutes', v_issued.absolute_expires_at);
        ELSE
          SELECT sessions.* INTO v_session
            FROM public.authentication_sessions AS sessions
           WHERE sessions.id = v_ceremony.session_id
             AND sessions.user_id = v_ceremony.user_id
             AND sessions.revoked_at IS NULL
             AND sessions.idle_expires_at > v_now
             AND sessions.absolute_expires_at > v_now
           FOR SHARE;
          IF v_session.id IS NULL THEN
            RAISE EXCEPTION USING ERRCODE = 'IBW03', MESSAGE = 'business session is no longer active';
          END IF;
          v_session_id := v_session.id;
          v_expires_at := LEAST(v_now + interval '30 minutes', v_session.absolute_expires_at);
        END IF;

        IF p_operation IN ('registration', 'authentication', 'session_mfa') THEN
          v_assurance_id := public.gen_random_uuid();
          INSERT INTO public.session_mfa_assurances (
            id, session_id, user_id, organization_id, branch_id, action_code,
            factor_class, verified_at, expires_at, created_at, updated_at
          ) VALUES (
            v_assurance_id, v_session_id, v_ceremony.user_id, v_ceremony.organization_id,
            v_branch_scope, 'identity.session.mfa', 'webauthn', v_now,
            v_expires_at, v_now, v_now
          );
        ELSIF p_operation = 'action_step_up' THEN
          IF NOT EXISTS (
            SELECT 1 FROM public.session_mfa_assurances AS assurances
             WHERE assurances.user_id = v_ceremony.user_id
               AND assurances.session_id = v_session_id
               AND assurances.organization_id = v_ceremony.organization_id
               AND assurances.action_code = 'identity.session.mfa'
               AND assurances.branch_id IS NOT DISTINCT FROM v_branch_scope
               AND assurances.invalidated_at IS NULL
               AND assurances.verified_at <= v_now
               AND assurances.expires_at > v_now
          ) THEN
            RAISE EXCEPTION USING ERRCODE = 'IBW04', MESSAGE = 'Session MFA is no longer active';
          END IF;
          v_assurance_id := public.gen_random_uuid();
          v_expires_at := LEAST(v_now + interval '2 minutes', v_session.absolute_expires_at);
          INSERT INTO public.business_action_assurances (
            id, ceremony_id, credential_id, user_id, session_id, organization_id,
            branch_id, action_code, resource_type, resource_reference,
            approval_decision, intent_digest, verified_at, expires_at,
            created_at, updated_at
          ) VALUES (
            v_assurance_id, v_ceremony.id, v_credential.id, v_ceremony.user_id,
            v_session_id, v_ceremony.organization_id, v_ceremony.branch_id,
            v_ceremony.action_code, v_ceremony.resource_type,
            v_ceremony.resource_reference, v_ceremony.approval_decision,
            v_ceremony.intent_digest, v_now, v_expires_at, v_now, v_now
          );
        ELSE
          RAISE EXCEPTION USING ERRCODE = 'IBW05', MESSAGE = 'unsupported business WebAuthn completion';
        END IF;

        INSERT INTO public.business_authentication_events (
          id, user_id, session_id, organization_id, branch_id, action,
          target_type, target_reference, outcome, metadata, occurred_at, created_at
        ) VALUES (
          public.gen_random_uuid(), v_ceremony.user_id, v_session_id,
          v_ceremony.organization_id, v_ceremony.branch_id,
          CASE p_operation
            WHEN 'registration' THEN 'identity.business.webauthn.registered'
            WHEN 'authentication' THEN 'identity.business.webauthn.authentication_succeeded'
            WHEN 'session_mfa' THEN 'identity.business.session_mfa.succeeded'
            ELSE 'identity.business.action_step_up.succeeded'
          END,
          CASE WHEN p_operation = 'action_step_up' THEN 'business_action_assurance'
            WHEN p_operation = 'session_mfa' THEN 'session_mfa_assurance'
            WHEN p_operation = 'authentication' THEN 'authentication_session'
            ELSE 'business_webauthn_credential' END,
          CASE WHEN p_operation IN ('action_step_up', 'session_mfa') THEN v_assurance_id::text
            WHEN p_operation = 'authentication' THEN v_session_id::text ELSE v_credential.id::text END,
          'succeeded',
          jsonb_build_object(
            'credential_id', v_credential.id,
            'policy_version', 'business-webauthn-step-up-v1',
            'action_code', v_ceremony.action_code,
            'intent_digest', v_ceremony.intent_digest
          ),
          v_now, v_now
        );
        UPDATE public.business_webauthn_ceremonies AS ceremonies
           SET outcome = 'succeeded', updated_at = v_now
         WHERE ceremonies.id = v_ceremony.id;

        RETURN QUERY SELECT v_credential.id, v_assurance_id, v_ceremony.user_id,
          v_ceremony.organization_id, v_session_id, v_session_secret, v_csrf_token,
          v_expires_at;
      END
      $function$;

      CREATE FUNCTION public.identity_business_webauthn_mark_failed(
        p_ceremony_id uuid
      ) RETURNS boolean
      LANGUAGE plpgsql VOLATILE SECURITY DEFINER
      SET search_path = pg_catalog, pg_temp
      AS $function$
      DECLARE
        v_changed integer;
      BEGIN
        UPDATE public.business_webauthn_ceremonies AS ceremonies
           SET outcome = 'failed', updated_at = clock_timestamp()
         WHERE ceremonies.id = p_ceremony_id
           AND ceremonies.outcome = 'attempted';
        GET DIAGNOSTICS v_changed = ROW_COUNT;
        RETURN v_changed = 1;
      END
      $function$;

      CREATE FUNCTION public.identity_consume_business_action_assurance(
        p_assurance_id uuid,
        p_user_id uuid,
        p_session_id uuid,
        p_organization_id uuid,
        p_branch_id uuid,
        p_action_code varchar,
        p_resource_type varchar,
        p_resource_reference varchar,
        p_approval_decision varchar,
        p_intent_digest varchar,
        p_consumption_reference uuid,
        p_evaluated_at timestamptz
      ) RETURNS TABLE(
        assurance_id uuid,
        verified_at timestamptz,
        expires_at timestamptz
      )
      LANGUAGE plpgsql VOLATILE SECURITY DEFINER
      SET search_path = pg_catalog, pg_temp
      AS $function$
      DECLARE
        v_record public.business_action_assurances%ROWTYPE;
        v_changed_at timestamptz;
      BEGIN
        SELECT assurances.* INTO v_record
          FROM public.business_action_assurances AS assurances
          JOIN public.authentication_sessions AS sessions
            ON sessions.id = assurances.session_id
           AND sessions.user_id = assurances.user_id
          JOIN public.business_webauthn_credentials AS credentials
            ON credentials.id = assurances.credential_id
         WHERE assurances.id = p_assurance_id
           AND assurances.user_id = p_user_id
           AND assurances.session_id = p_session_id
           AND assurances.organization_id = p_organization_id
           AND assurances.branch_id = p_branch_id
           AND assurances.action_code = p_action_code
           AND assurances.resource_type = p_resource_type
           AND assurances.resource_reference = p_resource_reference
           AND assurances.approval_decision = p_approval_decision
           AND assurances.intent_digest = p_intent_digest
           AND assurances.consumed_at IS NULL
           AND assurances.verified_at <= p_evaluated_at
           AND assurances.expires_at > p_evaluated_at
           AND sessions.revoked_at IS NULL
           AND sessions.idle_expires_at > p_evaluated_at
           AND sessions.absolute_expires_at > p_evaluated_at
           AND credentials.revoked_at IS NULL
         FOR UPDATE OF assurances;
        IF v_record.id IS NULL THEN
          RETURN;
        END IF;

        v_changed_at := GREATEST(p_evaluated_at, v_record.updated_at + interval '1 microsecond');
        UPDATE public.business_action_assurances AS assurances
           SET consumed_at = p_evaluated_at,
               consumption_reference = p_consumption_reference,
               updated_at = v_changed_at
         WHERE assurances.id = v_record.id;
        INSERT INTO public.business_authentication_events (
          id, user_id, session_id, organization_id, branch_id, action,
          target_type, target_reference, outcome, metadata, occurred_at, created_at
        ) VALUES (
          public.gen_random_uuid(), p_user_id, p_session_id, p_organization_id,
          p_branch_id, 'identity.business.action_assurance.consumed',
          'business_action_assurance', v_record.id::text, 'consumed',
          jsonb_build_object(
            'action_code', p_action_code,
            'resource_type', p_resource_type,
            'resource_reference', p_resource_reference,
            'approval_decision', p_approval_decision,
            'intent_digest', p_intent_digest,
            'consumption_reference', p_consumption_reference
          ),
          p_evaluated_at, v_changed_at
        );
        RETURN QUERY SELECT v_record.id, v_record.verified_at, v_record.expires_at;
      END
      $function$;

      CREATE FUNCTION public.identity_revoke_business_webauthn_for_recovery(
        p_user_id uuid,
        p_invalidation_reference uuid,
        p_event_time timestamptz
      ) RETURNS integer
      LANGUAGE plpgsql VOLATILE SECURITY DEFINER
      SET search_path = pg_catalog, pg_temp
      AS $function$
      DECLARE
        v_user public.users%ROWTYPE;
        v_credential record;
        v_count integer := 0;
        v_event_time timestamptz;
      BEGIN
        SELECT users.* INTO v_user
          FROM public.users AS users
         WHERE users.id = p_user_id AND users.status = 'active'
         FOR SHARE;
        IF v_user.id IS NULL OR p_event_time IS NULL OR p_invalidation_reference IS NULL THEN
          RETURN 0;
        END IF;
        v_event_time := GREATEST(p_event_time, clock_timestamp());

        UPDATE public.session_mfa_assurances AS assurances
           SET invalidated_at = v_event_time,
               invalidation_reference = p_invalidation_reference,
               updated_at = GREATEST(v_event_time, assurances.updated_at + interval '1 microsecond')
         WHERE assurances.user_id = v_user.id
           AND assurances.invalidated_at IS NULL
           AND EXISTS (
             SELECT 1 FROM public.authentication_sessions AS sessions
              WHERE sessions.id = assurances.session_id
                AND sessions.user_id = v_user.id
                AND sessions.revoked_at IS NOT NULL
           );
        UPDATE public.business_webauthn_ceremonies AS ceremonies
           SET consumed_at = v_event_time,
               outcome = 'invalidated',
               updated_at = GREATEST(v_event_time, ceremonies.updated_at + interval '1 microsecond')
         WHERE ceremonies.user_id = v_user.id
           AND ceremonies.consumed_at IS NULL;

        FOR v_credential IN
          UPDATE public.business_webauthn_credentials AS credentials
             SET revoked_at = v_event_time,
                 revocation_reason = 'workforce_recovery_issued',
                 lock_version = credentials.lock_version + 1,
                 updated_at = GREATEST(v_event_time, credentials.updated_at + interval '1 microsecond')
           WHERE credentials.user_id = v_user.id
             AND credentials.revoked_at IS NULL
          RETURNING credentials.id
        LOOP
          v_count := v_count + 1;
          INSERT INTO public.business_authentication_events (
            id, user_id, organization_id, action, target_type, target_reference,
            outcome, metadata, occurred_at, created_at
          ) VALUES (
            public.gen_random_uuid(), v_user.id, v_user.organization_id,
            'identity.business.webauthn.revoked_for_recovery',
            'business_webauthn_credential', v_credential.id::text, 'revoked',
            jsonb_build_object(
              'reason', 'workforce_recovery_issued',
              'invalidation_reference', p_invalidation_reference
            ),
            v_event_time, v_event_time
          );
        END LOOP;
        RETURN v_count;
      END
      $function$;

      REVOKE ALL ON FUNCTION
        public.identity_business_webauthn_authentication_context(uuid, varchar, uuid),
        public.identity_business_webauthn_authenticated_context(uuid, uuid, uuid, varchar, varchar),
        public.identity_business_webauthn_create_ceremony(
          uuid, uuid, uuid, varchar, varchar, varchar, varchar, varchar, varchar, text, timestamptz
        ),
        public.identity_business_webauthn_claim_ceremony(uuid, varchar, uuid, uuid, uuid),
        public.identity_business_webauthn_credential(uuid, varchar),
        public.identity_business_webauthn_complete(
          uuid, varchar, uuid, varchar, text, bigint, varchar, varchar, jsonb, boolean, boolean
        ),
        public.identity_business_webauthn_mark_failed(uuid),
        public.identity_consume_business_action_assurance(
          uuid, uuid, uuid, uuid, uuid, varchar, varchar, varchar, varchar, varchar, uuid, timestamptz
        ),
        public.identity_revoke_business_webauthn_for_recovery(uuid, uuid, timestamptz)
      FROM PUBLIC;
    SQL
  end
end
