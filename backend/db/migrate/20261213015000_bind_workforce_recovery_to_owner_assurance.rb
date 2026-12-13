class BindWorkforceRecoveryToOwnerAssurance < ActiveRecord::Migration[8.1]
  def up
    execute <<~SQL
      DROP FUNCTION public.identity_revoke_business_webauthn_for_recovery(
        uuid, uuid, timestamptz
      );

      CREATE FUNCTION public.identity_revoke_business_webauthn_for_recovery(
        p_user_id uuid,
        p_brand_id uuid,
        p_owner_identity_id uuid,
        p_owner_session_id uuid,
        p_assurance_consumption_reference uuid,
        p_command_intent_digest varchar,
        p_event_time timestamptz
      ) RETURNS integer
      LANGUAGE plpgsql VOLATILE SECURITY DEFINER
      SET search_path = pg_catalog, pg_temp
      AS $function$
      DECLARE
        v_user public.users%ROWTYPE;
        v_authority public.owner_webauthn_ceremonies%ROWTYPE;
        v_credential record;
        v_count integer := 0;
        v_event_time timestamptz;
      BEGIN
        v_event_time := clock_timestamp();
        IF p_user_id IS NULL OR p_brand_id IS NULL OR p_owner_identity_id IS NULL
           OR p_owner_session_id IS NULL OR p_assurance_consumption_reference IS NULL
           OR p_event_time IS NULL
           OR p_command_intent_digest !~ '^[0-9a-f]{64}$'
           OR abs(extract(epoch FROM (v_event_time - p_event_time))) > 60 THEN
          RAISE EXCEPTION USING
            ERRCODE = '42501',
            MESSAGE = 'valid Owner recovery command authority is required';
        END IF;

        PERFORM pg_advisory_xact_lock(
          hashtextextended(p_assurance_consumption_reference::text, 0)
        );

        SELECT users.* INTO v_user
          FROM public.users AS users
          JOIN public.organizations AS organizations
            ON organizations.id = users.organization_id
           AND organizations.brand_id = p_brand_id
         WHERE users.id = p_user_id
           AND users.status = 'active'
         FOR SHARE OF users;

        SELECT ceremonies.* INTO v_authority
          FROM public.owner_webauthn_ceremonies AS ceremonies
          JOIN public.owner_authentication_sessions AS sessions
            ON sessions.id = ceremonies.session_id
           AND sessions.owner_identity_id = ceremonies.owner_identity_id
          JOIN public.owner_identities AS owners
            ON owners.id = ceremonies.owner_identity_id
          JOIN public.brand_owner_memberships AS memberships
            ON memberships.owner_identity_id = owners.id
           AND memberships.brand_id = p_brand_id
         WHERE ceremonies.owner_identity_id = p_owner_identity_id
           AND ceremonies.session_id = p_owner_session_id
           AND ceremonies.purpose = 'step_up'
           AND ceremonies.action_code = 'platform.owner.workforce.recovery.issue'
           AND ceremonies.target_id = p_user_id
           AND ceremonies.command_intent_digest = p_command_intent_digest
           AND ceremonies.outcome = 'succeeded'
           AND ceremonies.assurance_consumption_reference = p_assurance_consumption_reference
           AND ceremonies.assurance_consumed_at IS NOT NULL
           AND ceremonies.assurance_consumed_at <= v_event_time
           AND ceremonies.assurance_consumed_at > v_event_time - interval '5 minutes'
           AND sessions.revoked_at IS NULL
           AND sessions.idle_expires_at > v_event_time
           AND sessions.absolute_expires_at > v_event_time
           AND sessions.security_version = owners.security_version
           AND owners.status = 'active'
           AND memberships.status = 'active'
           AND memberships.effective_from <= v_event_time
           AND memberships.ended_at IS NULL
           AND NOT EXISTS (
             SELECT 1
               FROM public.business_authentication_events AS prior_events
              WHERE prior_events.action = 'identity.business.webauthn.recovery_authority.consumed'
                AND prior_events.metadata ->> 'assurance_consumption_reference' =
                    p_assurance_consumption_reference::text
           )
         FOR SHARE OF ceremonies, sessions, owners, memberships;

        IF v_user.id IS NULL OR v_authority.id IS NULL THEN
          RAISE EXCEPTION USING
            ERRCODE = '42501',
            MESSAGE = 'valid Owner recovery command authority is required';
        END IF;

        INSERT INTO public.business_authentication_events (
          id, user_id, session_id, organization_id, action, target_type,
          target_reference, outcome, metadata, occurred_at, created_at
        ) VALUES (
          public.gen_random_uuid(), v_user.id, NULL, v_user.organization_id,
          'identity.business.webauthn.recovery_authority.consumed',
          'workforce_user', v_user.id::text, 'consumed',
          jsonb_build_object(
            'brand_id', p_brand_id,
            'owner_identity_id', p_owner_identity_id,
            'owner_session_id', p_owner_session_id,
            'command_intent_digest', p_command_intent_digest,
            'assurance_consumption_reference', p_assurance_consumption_reference
          ),
          v_event_time, v_event_time
        );

        UPDATE public.session_mfa_assurances AS assurances
           SET invalidated_at = v_event_time,
               invalidation_reference = p_assurance_consumption_reference,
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
              'invalidation_reference', p_assurance_consumption_reference
            ),
            v_event_time, v_event_time
          );
        END LOOP;
        RETURN v_count;
      END
      $function$;

      REVOKE ALL ON FUNCTION public.identity_revoke_business_webauthn_for_recovery(
        uuid, uuid, uuid, uuid, uuid, varchar, timestamptz
      ) FROM PUBLIC;
    SQL
  end

  def down
    raise ActiveRecord::IrreversibleMigration,
      "consumed workforce recovery command authority is retained security evidence"
  end
end
