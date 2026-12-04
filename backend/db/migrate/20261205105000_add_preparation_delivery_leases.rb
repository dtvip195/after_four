class AddPreparationDeliveryLeases < ActiveRecord::Migration[8.1]
  LOCK_TIMEOUT = "5s"
  STATEMENT_TIMEOUT = "5min"

  def up
    execute "SET LOCAL lock_timeout = '#{LOCK_TIMEOUT}'"
    execute "SET LOCAL statement_timeout = '#{STATEMENT_TIMEOUT}'"
    execute "LOCK TABLE public.outbox_events IN SHARE ROW EXCLUSIVE MODE"
    execute "LOCK TABLE public.preparation_dispatches IN SHARE ROW EXCLUSIVE MODE"
    execute "LOCK TABLE public.preparation_dispatch_attempts IN ACCESS EXCLUSIVE MODE"
    reject_unleased_system_attempts!

    add_column :preparation_dispatch_attempts, :lease_token, :uuid
    add_column :preparation_dispatch_attempts, :lease_owner, :string, limit: 200
    add_column :preparation_dispatch_attempts, :lease_expires_at, :timestamp, precision: 6
    add_column :preparation_dispatch_attempts, :heartbeat_at, :timestamp, precision: 6
    add_index :preparation_dispatch_attempts, :lease_token,
      unique: true,
      where: "lease_token IS NOT NULL",
      name: "index_preparation_dispatch_attempts_on_lease_token"
    add_check_constraint :preparation_dispatch_attempts,
      <<~SQL.squish,
        (actor_type = 'human' AND lease_token IS NULL AND lease_owner IS NULL
          AND lease_expires_at IS NULL AND heartbeat_at IS NULL)
        OR (actor_type = 'system' AND (
          (status IN ('succeeded', 'failed') AND lease_token IS NULL AND lease_owner IS NULL
            AND lease_expires_at IS NULL AND heartbeat_at IS NULL)
          OR (lease_token IS NOT NULL
            AND char_length(btrim(lease_owner)) BETWEEN 1 AND 200
            AND lease_expires_at IS NOT NULL AND heartbeat_at IS NOT NULL
            AND lease_expires_at > started_at AND heartbeat_at >= started_at)
        ))
      SQL
      name: "preparation_dispatch_attempts_lease_shape"

    create_table :preparation_dispatch_quarantines, id: :uuid do |table|
      table.uuid :outbox_event_id, null: false
      table.uuid :preparation_dispatch_id
      table.string :reason_code, null: false, limit: 80
      table.uuid :failure_reference, null: false
      table.uuid :system_invocation_id, null: false
      table.string :payload_digest, null: false, limit: 64
      table.timestamp :quarantined_at, null: false, precision: 6
      table.timestamp :created_at, null: false, precision: 6
    end
    add_index :preparation_dispatch_quarantines, :outbox_event_id,
      unique: true,
      name: "index_preparation_dispatch_quarantines_on_outbox_event"
    add_index :preparation_dispatch_quarantines,
      [ :quarantined_at, :outbox_event_id ],
      name: "index_preparation_dispatch_quarantines_on_time"
    add_foreign_key :preparation_dispatch_quarantines, :outbox_events, on_delete: :restrict
    add_foreign_key :preparation_dispatch_quarantines, :preparation_dispatches,
      column: :preparation_dispatch_id,
      on_delete: :restrict
    add_check_constraint :preparation_dispatch_quarantines,
      "char_length(btrim(reason_code)) BETWEEN 1 AND 80",
      name: "preparation_dispatch_quarantines_reason_present"
    add_check_constraint :preparation_dispatch_quarantines,
      "payload_digest ~ '^[0-9a-f]{64}$'",
      name: "preparation_dispatch_quarantines_payload_digest_format"

    execute <<~SQL
      CREATE OR REPLACE FUNCTION public.protect_preparation_dispatch_attempt_evidence()
      RETURNS trigger
      LANGUAGE plpgsql
      SET search_path = pg_catalog, public
      AS $function$
      BEGIN
        IF TG_OP = 'DELETE' OR OLD.status <> 'started'
           OR NEW.id IS DISTINCT FROM OLD.id
           OR NEW.preparation_dispatch_id IS DISTINCT FROM OLD.preparation_dispatch_id
           OR NEW.attempt_number IS DISTINCT FROM OLD.attempt_number
           OR NEW.idempotency_key IS DISTINCT FROM OLD.idempotency_key
           OR NEW.actor_type IS DISTINCT FROM OLD.actor_type
           OR NEW.actor_id IS DISTINCT FROM OLD.actor_id
           OR NEW.outbox_event_id IS DISTINCT FROM OLD.outbox_event_id
           OR NEW.system_invocation_id IS DISTINCT FROM OLD.system_invocation_id
           OR NEW.started_at IS DISTINCT FROM OLD.started_at
           OR NEW.created_at IS DISTINCT FROM OLD.created_at
           OR NEW.lease_token IS DISTINCT FROM OLD.lease_token
           OR NEW.lease_owner IS DISTINCT FROM OLD.lease_owner THEN
          RAISE EXCEPTION 'preparation_dispatch_attempt_immutable'
            USING ERRCODE = '23514', CONSTRAINT = 'preparation_dispatch_attempt_immutable';
        END IF;

        IF NEW.status = 'started' THEN
          IF NEW.completed_at IS DISTINCT FROM OLD.completed_at
             OR NEW.failure_classification IS DISTINCT FROM OLD.failure_classification
             OR NEW.error_code IS DISTINCT FROM OLD.error_code
             OR NEW.failure_reference IS DISTINCT FROM OLD.failure_reference
             OR NEW.lease_expires_at < OLD.lease_expires_at
             OR NEW.heartbeat_at < OLD.heartbeat_at THEN
            RAISE EXCEPTION 'preparation_dispatch_attempt_immutable'
              USING ERRCODE = '23514', CONSTRAINT = 'preparation_dispatch_attempt_immutable';
          END IF;
        ELSIF NEW.status NOT IN ('succeeded', 'failed')
           OR NEW.lease_expires_at IS DISTINCT FROM OLD.lease_expires_at
           OR NEW.heartbeat_at IS DISTINCT FROM OLD.heartbeat_at THEN
          RAISE EXCEPTION 'preparation_dispatch_attempt_immutable'
            USING ERRCODE = '23514', CONSTRAINT = 'preparation_dispatch_attempt_immutable';
        END IF;
        RETURN NEW;
      END;
      $function$;

      CREATE FUNCTION public.protect_preparation_dispatch_quarantine()
      RETURNS trigger
      LANGUAGE plpgsql
      SECURITY DEFINER
      SET search_path = pg_catalog, pg_temp
      AS $function$
      BEGIN
        RAISE EXCEPTION 'preparation_dispatch_quarantine_immutable'
          USING ERRCODE = '23514', CONSTRAINT = 'preparation_dispatch_quarantine_immutable';
      END;
      $function$;

      CREATE TRIGGER preparation_dispatch_quarantines_reject_mutation
      BEFORE UPDATE OR DELETE ON public.preparation_dispatch_quarantines
      FOR EACH ROW EXECUTE FUNCTION public.protect_preparation_dispatch_quarantine();

      CREATE FUNCTION public.preparation_claim_dispatch_delivery(
        p_outbox_event_id uuid,
        p_system_invocation_id uuid,
        p_lease_token uuid,
        p_lease_owner varchar,
        p_lease_expires_at timestamptz,
        p_maximum_attempts integer,
        p_now timestamptz
      ) RETURNS uuid
      LANGUAGE plpgsql
      SECURITY DEFINER
      SET search_path = pg_catalog, pg_temp
      AS $function$
      DECLARE
        v_event public.outbox_events%ROWTYPE;
        v_latest public.preparation_dispatch_attempts%ROWTYPE;
        v_number integer;
        v_attempt_id uuid := public.gen_random_uuid();
      BEGIN
        IF p_system_invocation_id IS DISTINCT FROM p_outbox_event_id
           OR p_lease_token IS NULL
           OR p_lease_owner IS NULL
           OR char_length(btrim(p_lease_owner)) NOT BETWEEN 1 AND 200
           OR p_lease_expires_at <= p_now
           OR p_maximum_attempts NOT BETWEEN 1 AND 32 THEN
          RAISE EXCEPTION 'preparation_dispatch_candidate_claim_invalid' USING ERRCODE = '42501';
        END IF;

        SELECT * INTO v_event
          FROM public.outbox_events
         WHERE id = p_outbox_event_id
         FOR UPDATE;
        IF NOT FOUND THEN
          RAISE EXCEPTION 'preparation_dispatch_candidate_event_missing' USING ERRCODE = '23514';
        END IF;
        IF v_event.event_type <> 'preparation.dispatch_requested'
           OR v_event.aggregate_type <> 'PreparationDispatch'
           OR v_event.status <> 'pending'
           OR v_event.available_at > p_now THEN
          RAISE EXCEPTION 'preparation_dispatch_candidate_event_inconsistent' USING ERRCODE = '23514';
        END IF;
        IF EXISTS (
          SELECT 1 FROM public.preparation_dispatch_quarantines
           WHERE outbox_event_id = v_event.id
        ) THEN
          RETURN NULL;
        END IF;

        PERFORM 1 FROM public.preparation_dispatches
         WHERE id = v_event.aggregate_id
         FOR UPDATE;
        IF NOT FOUND THEN
          RAISE EXCEPTION 'preparation_dispatch_candidate_dispatch_missing' USING ERRCODE = '23514';
        END IF;

        SELECT * INTO v_latest
          FROM public.preparation_dispatch_attempts
         WHERE outbox_event_id = v_event.id
         ORDER BY attempt_number DESC
         LIMIT 1
         FOR UPDATE;
        IF FOUND AND v_latest.status = 'started' THEN
          IF v_latest.lease_expires_at > p_now THEN
            RETURN NULL;
          END IF;
          UPDATE public.preparation_dispatch_attempts
             SET status = 'failed', completed_at = p_now,
                 failure_classification = 'transient', error_code = 'worker_lease_expired',
                 failure_reference = public.gen_random_uuid(), updated_at = p_now
           WHERE id = v_latest.id;
        END IF;

        SELECT count(*)::integer + 1 INTO v_number
          FROM public.preparation_dispatch_attempts
         WHERE outbox_event_id = v_event.id;
        IF v_number > p_maximum_attempts THEN
          RETURN NULL;
        END IF;

        INSERT INTO public.preparation_dispatch_attempts (
          id, preparation_dispatch_id, outbox_event_id, attempt_number, status,
          idempotency_key, actor_type, actor_id, system_invocation_id,
          lease_token, lease_owner, lease_expires_at, heartbeat_at,
          started_at, created_at, updated_at
        ) VALUES (
          v_attempt_id, v_event.aggregate_id, v_event.id, v_number, 'started',
          'delivery/' || v_event.id::text || '/' || v_number::text,
          'system', NULL, p_system_invocation_id,
          p_lease_token, btrim(p_lease_owner), p_lease_expires_at, p_now,
          p_now, p_now, p_now
        );
        RETURN v_attempt_id;
      END;
      $function$;

      CREATE FUNCTION public.preparation_heartbeat_dispatch_delivery(
        p_attempt_id uuid,
        p_lease_token uuid,
        p_lease_expires_at timestamptz,
        p_now timestamptz
      ) RETURNS boolean
      LANGUAGE plpgsql
      SECURITY DEFINER
      SET search_path = pg_catalog, pg_temp
      AS $function$
      DECLARE
        v_attempt public.preparation_dispatch_attempts%ROWTYPE;
      BEGIN
        SELECT * INTO STRICT v_attempt
          FROM public.preparation_dispatch_attempts
         WHERE id = p_attempt_id
         FOR UPDATE;
        IF v_attempt.status <> 'started'
           OR v_attempt.lease_token IS DISTINCT FROM p_lease_token
           OR v_attempt.lease_expires_at <= p_now
           OR p_lease_expires_at <= p_now THEN
          RAISE EXCEPTION 'preparation_dispatch_lease_inactive' USING ERRCODE = '42501';
        END IF;
        UPDATE public.preparation_dispatch_attempts
           SET heartbeat_at = p_now,
               lease_expires_at = greatest(v_attempt.lease_expires_at, p_lease_expires_at),
               updated_at = p_now
         WHERE id = p_attempt_id;
        RETURN TRUE;
      EXCEPTION WHEN no_data_found THEN
        RAISE EXCEPTION 'preparation_dispatch_lease_missing' USING ERRCODE = '42501';
      END;
      $function$;

      CREATE FUNCTION public.preparation_succeed_dispatch_delivery(
        p_attempt_id uuid,
        p_lease_token uuid,
        p_now timestamptz
      ) RETURNS boolean
      LANGUAGE plpgsql
      SECURITY DEFINER
      SET search_path = pg_catalog, pg_temp
      AS $function$
      DECLARE
        v_attempt public.preparation_dispatch_attempts%ROWTYPE;
      BEGIN
        SELECT * INTO STRICT v_attempt
          FROM public.preparation_dispatch_attempts
         WHERE id = p_attempt_id
         FOR UPDATE;
        IF v_attempt.status <> 'started'
           OR v_attempt.lease_token IS DISTINCT FROM p_lease_token
           OR v_attempt.lease_expires_at <= p_now THEN
          RAISE EXCEPTION 'preparation_dispatch_lease_inactive' USING ERRCODE = '42501';
        END IF;
        UPDATE public.preparation_dispatch_attempts
           SET status = 'succeeded', completed_at = p_now, updated_at = p_now
         WHERE id = p_attempt_id;
        RETURN TRUE;
      EXCEPTION WHEN no_data_found THEN
        RAISE EXCEPTION 'preparation_dispatch_lease_missing' USING ERRCODE = '42501';
      END;
      $function$;

      CREATE FUNCTION public.preparation_fail_dispatch_delivery(
        p_attempt_id uuid,
        p_lease_token uuid,
        p_classification varchar,
        p_error_code varchar,
        p_failure_reference uuid,
        p_retry_at timestamptz,
        p_now timestamptz
      ) RETURNS boolean
      LANGUAGE plpgsql
      SECURITY DEFINER
      SET search_path = pg_catalog, pg_temp
      AS $function$
      DECLARE
        v_outbox_event_id uuid;
        v_attempt public.preparation_dispatch_attempts%ROWTYPE;
      BEGIN
        SELECT outbox_event_id INTO STRICT v_outbox_event_id
          FROM public.preparation_dispatch_attempts
         WHERE id = p_attempt_id;
        PERFORM 1 FROM public.outbox_events
         WHERE id = v_outbox_event_id
         FOR UPDATE;
        SELECT * INTO STRICT v_attempt
          FROM public.preparation_dispatch_attempts
         WHERE id = p_attempt_id
         FOR UPDATE;
        IF v_attempt.status <> 'started'
           OR v_attempt.lease_token IS DISTINCT FROM p_lease_token
           OR p_classification NOT IN ('transient', 'unsupported', 'evidence_integrity', 'permanent')
           OR p_error_code IS NULL OR char_length(btrim(p_error_code)) NOT BETWEEN 1 AND 120
           OR p_failure_reference IS NULL
           OR (p_classification = 'transient') IS DISTINCT FROM (p_retry_at IS NOT NULL) THEN
          RAISE EXCEPTION 'preparation_dispatch_lease_inactive' USING ERRCODE = '42501';
        END IF;
        UPDATE public.preparation_dispatch_attempts
           SET status = 'failed', completed_at = p_now,
               failure_classification = p_classification, error_code = btrim(p_error_code),
               failure_reference = p_failure_reference, updated_at = p_now
         WHERE id = p_attempt_id;
        IF p_classification = 'transient' THEN
          UPDATE public.outbox_events
             SET available_at = p_retry_at, updated_at = p_now
           WHERE id = v_outbox_event_id AND status = 'pending';
        END IF;
        RETURN TRUE;
      EXCEPTION WHEN no_data_found THEN
        RAISE EXCEPTION 'preparation_dispatch_lease_missing' USING ERRCODE = '42501';
      END;
      $function$;

      CREATE FUNCTION public.preparation_quarantine_dispatch_event(
        p_outbox_event_id uuid,
        p_reason_code varchar,
        p_failure_reference uuid,
        p_system_invocation_id uuid,
        p_now timestamptz
      ) RETURNS uuid
      LANGUAGE plpgsql
      SECURITY DEFINER
      SET search_path = pg_catalog, pg_temp
      AS $function$
      DECLARE
        v_event public.outbox_events%ROWTYPE;
        v_quarantine_id uuid;
      BEGIN
        SELECT * INTO STRICT v_event
          FROM public.outbox_events
         WHERE id = p_outbox_event_id
         FOR UPDATE;
        IF v_event.event_type <> 'preparation.dispatch_requested'
           OR p_reason_code IS NULL OR char_length(btrim(p_reason_code)) NOT BETWEEN 1 AND 80
           OR p_failure_reference IS NULL
           OR p_system_invocation_id IS DISTINCT FROM p_outbox_event_id THEN
          RAISE EXCEPTION 'preparation_dispatch_quarantine_invalid' USING ERRCODE = '42501';
        END IF;
        SELECT id INTO v_quarantine_id
          FROM public.preparation_dispatch_quarantines
         WHERE outbox_event_id = p_outbox_event_id;
        IF FOUND THEN
          RETURN v_quarantine_id;
        END IF;
        v_quarantine_id := public.gen_random_uuid();
        INSERT INTO public.preparation_dispatch_quarantines (
          id, outbox_event_id, preparation_dispatch_id, reason_code,
          failure_reference, system_invocation_id, payload_digest,
          quarantined_at, created_at
        ) VALUES (
          v_quarantine_id, v_event.id,
          CASE WHEN v_event.aggregate_type = 'PreparationDispatch'
                    AND EXISTS (SELECT 1 FROM public.preparation_dispatches WHERE id = v_event.aggregate_id)
               THEN v_event.aggregate_id ELSE NULL END,
          btrim(p_reason_code), p_failure_reference, p_system_invocation_id,
          encode(public.digest(convert_to(v_event.payload::text, 'UTF8'), 'sha256'), 'hex'),
          p_now, p_now
        );
        RETURN v_quarantine_id;
      EXCEPTION WHEN no_data_found THEN
        RAISE EXCEPTION 'preparation_dispatch_quarantine_event_missing' USING ERRCODE = '42501';
      END;
      $function$;

      REVOKE ALL ON TABLE public.preparation_dispatch_quarantines FROM PUBLIC;
      REVOKE ALL ON FUNCTION public.preparation_claim_dispatch_delivery(
        uuid, uuid, uuid, varchar, timestamptz, integer, timestamptz
      ) FROM PUBLIC;
      REVOKE ALL ON FUNCTION public.preparation_heartbeat_dispatch_delivery(
        uuid, uuid, timestamptz, timestamptz
      ) FROM PUBLIC;
      REVOKE ALL ON FUNCTION public.preparation_succeed_dispatch_delivery(
        uuid, uuid, timestamptz
      ) FROM PUBLIC;
      REVOKE ALL ON FUNCTION public.preparation_fail_dispatch_delivery(
        uuid, uuid, varchar, varchar, uuid, timestamptz, timestamptz
      ) FROM PUBLIC;
      REVOKE ALL ON FUNCTION public.preparation_quarantine_dispatch_event(
        uuid, varchar, uuid, uuid, timestamptz
      ) FROM PUBLIC;
    SQL
  end

  def down
    raise ActiveRecord::IrreversibleMigration,
      "Preparation delivery leases and quarantine evidence must be retained"
  end

  private

  def reject_unleased_system_attempts!
    count = select_value(<<~SQL).to_i
      SELECT count(*) FROM public.preparation_dispatch_attempts
       WHERE actor_type = 'system' AND status = 'started'
    SQL
    return if count.zero?

    raise ActiveRecord::MigrationError,
      "Preparation lease preflight found #{count} started historical system attempt(s) without " \
      "lease evidence; preserve and classify them before retrying migration 20261205105000"
  end
end
