require_relative "20261204104000_prove_catalog_price_replay_across_owner_boundary"

class BindCatalogPriceCreationToActor < ActiveRecord::Migration[8.1]
  def up
    repair_stale_identity_lockout_expiry!
    repair_missing_request_bound_replay_boundary!
    add_column :catalog_price_versions, :created_by_actor_id, :uuid
    reconcile_retained_price_provenance!
    add_foreign_key :catalog_price_versions, :users,
      column: [ :created_by_actor_id, :organization_id ],
      primary_key: [ :id, :organization_id ],
      on_delete: :restrict,
      name: "fk_catalog_price_versions_actor_organization"
    provenance_shape = <<~SQL.squish
      (
        created_by_actor_id IS NULL
        AND NOT (creation_result ? 'created_by_actor_id')
      ) OR (
        created_by_actor_id IS NOT NULL
        AND (
          NOT (creation_result ? 'created_by_actor_id')
          OR (
            jsonb_typeof(creation_result->'created_by_actor_id') = 'string'
            AND creation_result->>'created_by_actor_id' = created_by_actor_id::text
          )
        )
      )
    SQL
    add_check_constraint :catalog_price_versions, provenance_shape,
      name: "catalog_price_versions_provenance_shape"
    remove_index :catalog_price_versions, name: "uq_catalog_price_versions_creation_request"
    add_index :catalog_price_versions,
      [ :organization_id, :created_by_actor_id, :creation_request_id ],
      unique: true,
      name: "uq_catalog_price_versions_actor_creation_request"

    create_exact_creation_integrity_function!
    protect_actor_identity!
    bind_runtime_insert_to_actor!
    create_actor_bound_receipt_lookup!
    create_actor_bound_completion!
    execute <<~SQL
      DROP FUNCTION public.audit_evidence_find_catalog_append_receipt(
        uuid, varchar, uuid, varchar, varchar
      );
    SQL
  end

  def down
    raise ActiveRecord::IrreversibleMigration,
      "Price creation actor identity and replay evidence cannot be detached safely"
  end

  private

  def repair_stale_identity_lockout_expiry!
    execute <<~SQL
      DO $migration$
      DECLARE
        definition text;
        stale_increment constant text := 'SET failed_attempts = failed_attempts + 1,';
        current_increment constant text :=
          'WHEN locked_at IS NOT NULL AND locked_at <= v_now - interval ''15 minutes'' THEN 1';
        stale_lock constant text :=
          'WHEN failed_attempts + 1 >= 5 THEN COALESCE(locked_at, v_now)';
        current_lock constant text :=
          'WHEN locked_at IS NOT NULL AND locked_at <= v_now - interval ''15 minutes'' THEN NULL';
      BEGIN
        definition := pg_get_functiondef(
          'public.identity_authenticate_credentials(uuid,varchar,varchar)'::regprocedure
        );
        IF position(current_increment IN definition) > 0
          AND position(current_lock IN definition) > 0 THEN
          RETURN;
        END IF;
        IF position(stale_increment IN definition) = 0
          OR position(stale_lock IN definition) = 0 THEN
          RAISE EXCEPTION
            'Identity authentication function has an unknown lockout-expiry definition';
        END IF;
        definition := replace(
          definition,
          stale_increment,
          E'SET failed_attempts = CASE\n' ||
            E'          WHEN locked_at IS NOT NULL AND locked_at <= v_now - interval ''15 minutes'' THEN 1\n' ||
            E'          ELSE failed_attempts + 1\n' ||
            E'        END,'
        );
        definition := replace(
          definition,
          stale_lock,
          current_lock || E'\n          ' || stale_lock
        );
        EXECUTE definition;
      END;
      $migration$;
    SQL
  end

  def repair_missing_request_bound_replay_boundary!
    replay_column = column_exists?(:catalog_runtime_mutation_contexts, :replay_key)
    request_bound_open = select_value(<<~SQL) == true
      SELECT to_regprocedure(
        'public.catalog_open_runtime_mutation(varchar,varchar,uuid,uuid,uuid,uuid,uuid,uuid,uuid,uuid,uuid,varchar)'
      ) IS NOT NULL
    SQL
    legacy_open = select_value(<<~SQL) == true
      SELECT to_regprocedure(
        'public.catalog_open_runtime_mutation(varchar,varchar,uuid,uuid,uuid,uuid,uuid,uuid,uuid,uuid,uuid)'
      ) IS NOT NULL
    SQL

    return if replay_column && request_bound_open && !legacy_open

    unless !replay_column && !request_bound_open && legacy_open
      raise ActiveRecord::IrreversibleMigration,
        "Price replay boundary is partially applied; automatic compatibility repair is unsafe"
    end

    say "repairing pre-1050 database that recorded 1040 before its request-bound contract existed"
    ProveCatalogPriceReplayAcrossOwnerBoundary.new.up
  end

  def reconcile_retained_price_provenance!
    execute <<~SQL
      LOCK TABLE public.catalog_price_versions IN ACCESS EXCLUSIVE MODE;
      LOCK TABLE public.organization_audit_event_catalog IN SHARE MODE;
      LOCK TABLE public.organization_audit_events IN SHARE MODE;

      COMMENT ON COLUMN public.catalog_price_versions.created_by_actor_id IS
        'Immutable creator identity. NULL means historical creator unverified; a non-NULL actor without an actor member in creation_result means historical actor verified; actor-bound creation_result identifies post-cutover creation.';

      CREATE TEMPORARY TABLE catalog_price_creation_backfill_1050
      ON COMMIT DROP
      AS
      WITH evidence AS (
        SELECT
          prices.id AS price_id,
          events.actor_user_id,
          CASE
            WHEN pg_input_is_valid(events.metadata->>'after_state', 'jsonb')
            THEN (events.metadata->>'after_state')::jsonb
          END AS after_state
        FROM public.catalog_price_versions AS prices
        JOIN public.organization_audit_events AS events
          ON events.organization_id = prices.organization_id
         AND events.target_type = 'catalog.price_version'
         AND events.target_id = prices.id
        JOIN public.organization_audit_event_catalog AS registrations
          ON registrations.registration_id = events.registration_id
         AND registrations.producer_key = events.producer_key
         AND registrations.event_type = events.event_type
         AND registrations.event_version = events.event_version
        JOIN public.users AS actors
          ON actors.id = events.actor_user_id
         AND actors.organization_id = prices.organization_id
        JOIN public.authentication_sessions AS sessions
          ON sessions.id = events.actor_session_id
         AND sessions.user_id = events.actor_user_id
        JOIN public.session_mfa_assurances AS assurances
          ON assurances.id = CASE
            WHEN events.metadata->>'assurance_reference' ~
              '^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$'
            THEN (events.metadata->>'assurance_reference')::uuid
          END
         AND assurances.session_id = events.actor_session_id
         AND assurances.user_id = events.actor_user_id
         AND assurances.organization_id = prices.organization_id
        JOIN public.role_assignments AS assignments
          ON assignments.id = CASE
            WHEN events.metadata->>'role_assignment_reference' ~
              '^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$'
            THEN (events.metadata->>'role_assignment_reference')::uuid
          END
         AND assignments.user_id = events.actor_user_id
         AND assignments.organization_id = prices.organization_id
        WHERE events.producer_key = 'catalog.commercial_administration'
          AND events.event_type = 'catalog.price_version.changed'
          AND events.event_version = 2
          AND events.outcome = 'succeeded'
          AND events.actor_type = 'human'
          AND events.metadata->>'operation' = 'price_create'
          AND events.metadata->>'capability' = 'catalog.price.manage'
          AND events.metadata->>'brand_reference' = prices.brand_id::text
          AND events.metadata->>'branch_reference' = prices.branch_id::text
          AND events.idempotency_key =
            'catalog.price.create/' || prices.id || '/' || prices.creation_request_id
          AND registrations.target_type = 'catalog.price_version'
          AND 'succeeded' = ANY(registrations.allowed_outcomes)
          AND events.recorded_at >= events.occurred_at
          AND abs(extract(epoch FROM events.occurred_at - prices.created_at)) <= 1
          AND events.metadata->>'before_state_digest' = encode(
            sha256(convert_to(events.metadata->>'before_state', 'UTF8')), 'hex'
          )
          AND events.metadata->>'after_state_digest' = encode(
            sha256(convert_to(events.metadata->>'after_state', 'UTF8')), 'hex'
          )
          AND sessions.authenticated_at <= events.occurred_at
          AND sessions.idle_expires_at > events.occurred_at
          AND sessions.absolute_expires_at > events.occurred_at
          AND (sessions.revoked_at IS NULL OR sessions.revoked_at > events.occurred_at)
          AND assurances.action_code = 'catalog.price.manage'
          AND assurances.verified_at <= events.occurred_at
          AND assurances.expires_at > events.occurred_at
          AND (assurances.invalidated_at IS NULL OR assurances.invalidated_at > events.occurred_at)
          AND (assurances.branch_id IS NULL OR assurances.branch_id = prices.branch_id)
          AND assignments.effective_from <= events.occurred_at
          AND (assignments.effective_until IS NULL OR assignments.effective_until > events.occurred_at)
          AND (assignments.terminated_at IS NULL OR assignments.terminated_at > events.occurred_at)
          AND (
            (assignments.role_code = 'owner'
              AND assignments.brand_id IS NULL AND assignments.branch_id IS NULL)
            OR
            (assignments.role_code = 'branch_manager'
              AND assignments.brand_id = prices.brand_id
              AND assignments.branch_id = prices.branch_id)
          )
      ), exact_evidence AS (
        SELECT evidence.price_id, evidence.actor_user_id
        FROM evidence
        JOIN public.catalog_price_versions AS prices ON prices.id = evidence.price_id
        WHERE evidence.after_state = prices.creation_result
           OR (
             jsonb_typeof(evidence.after_state) = 'object'
             AND evidence.after_state - ARRAY[
               'amount_minor', 'effective_from', 'effective_until'
             ] = prices.creation_result - ARRAY[
               'amount_minor', 'effective_from', 'effective_until'
             ]
             AND evidence.after_state->>'amount_minor' =
               prices.creation_result->>'amount_minor'
             AND CASE WHEN pg_input_is_valid(
               evidence.after_state->>'effective_from', 'timestamp with time zone'
             ) THEN (evidence.after_state->>'effective_from')::timestamptz END =
               (prices.creation_result->>'effective_from')::timestamptz
             AND (
               (
                 evidence.after_state->'effective_until' = 'null'::jsonb
                 AND prices.creation_result->'effective_until' = 'null'::jsonb
               )
               OR (
                 CASE WHEN pg_input_is_valid(
                   evidence.after_state->>'effective_until', 'timestamp with time zone'
                 ) THEN (evidence.after_state->>'effective_until')::timestamptz END =
                   (prices.creation_result->>'effective_until')::timestamptz
               )
             )
           )
           OR (
             jsonb_typeof(evidence.after_state) = 'array'
             AND jsonb_array_length(evidence.after_state) = 1
             AND evidence.after_state->0->>'table_name' = 'catalog_price_versions'
             AND evidence.after_state->0->>'target_type' = 'catalog.price_version'
             AND evidence.after_state->0->>'target_id' = prices.id::text
             AND evidence.after_state->0->'state'->>'id' = prices.id::text
             AND evidence.after_state->0->'state'->>'organization_id' = prices.organization_id::text
             AND evidence.after_state->0->'state'->>'brand_id' = prices.brand_id::text
             AND evidence.after_state->0->'state'->>'branch_id' = prices.branch_id::text
             AND evidence.after_state->0->'state'->>'variant_id' = prices.variant_id::text
             AND evidence.after_state->0->'state'->>'creation_request_id' = prices.creation_request_id
             AND evidence.after_state->0->'state'->>'creation_request_fingerprint' =
               prices.creation_request_fingerprint
             AND evidence.after_state->0->'state'->'creation_result' = prices.creation_result
           )
      )
      SELECT price_id, (array_agg(actor_user_id))[1] AS actor_user_id
      FROM exact_evidence
      GROUP BY price_id
      HAVING count(*) = 1 AND count(DISTINCT actor_user_id) = 1;

      UPDATE public.catalog_price_versions AS prices
      SET created_by_actor_id = evidence.actor_user_id
      FROM catalog_price_creation_backfill_1050 AS evidence
      WHERE prices.id = evidence.price_id;

    SQL
  end

  def create_exact_creation_integrity_function!
    execute <<~SQL
      CREATE OR REPLACE FUNCTION public.catalog_validate_price_creation_integrity()
      RETURNS trigger
      LANGUAGE plpgsql VOLATILE
      SET search_path = pg_catalog, pg_temp
      AS $function$
      DECLARE
        expected_fingerprint varchar;
        actual_keys text[];
        expected_keys constant text[] := ARRAY[
          'amount_minor', 'branch_id', 'brand_id', 'cancelled_at', 'created_by_actor_id',
          'creation_request_id', 'currency_code', 'effective_from', 'effective_until', 'id',
          'lifecycle_status', 'lock_version', 'organization_id',
          'publication_decision_reference', 'published_at', 'submitted_at', 'variant_id'
        ];
        canonical_effective_from varchar;
        canonical_effective_until varchar;
      BEGIN
        IF NEW.created_by_actor_id IS NULL THEN
          RAISE EXCEPTION 'New Price creation requires an actor from trusted authorization context'
            USING ERRCODE = '23514', CONSTRAINT = 'catalog_price_versions_creation_actor_required';
        END IF;

        canonical_effective_from := to_char(
          NEW.effective_from AT TIME ZONE 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS.US"Z"'
        );
        canonical_effective_until := CASE WHEN NEW.effective_until IS NULL THEN NULL ELSE
          to_char(NEW.effective_until AT TIME ZONE 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS.US"Z"')
        END;
        expected_fingerprint := encode(
          sha256(convert_to(
            concat_ws(chr(31),
              NEW.amount_minor::text,
              NEW.branch_id::text,
              NEW.brand_id::text,
              NEW.created_by_actor_id::text,
              canonical_effective_from,
              COALESCE(canonical_effective_until, '<null>'),
              NEW.organization_id::text,
              NEW.variant_id::text
            ),
            'UTF8'
          )),
          'hex'
        );
        SELECT array_agg(key ORDER BY key) INTO actual_keys
        FROM jsonb_object_keys(NEW.creation_result) AS keys(key);

        IF NEW.creation_request_fingerprint IS DISTINCT FROM expected_fingerprint
          OR actual_keys IS DISTINCT FROM expected_keys
          OR jsonb_typeof(NEW.creation_result->'id') <> 'string'
          OR NEW.creation_result->>'id' IS DISTINCT FROM NEW.id::text
          OR jsonb_typeof(NEW.creation_result->'organization_id') <> 'string'
          OR NEW.creation_result->>'organization_id' IS DISTINCT FROM NEW.organization_id::text
          OR jsonb_typeof(NEW.creation_result->'brand_id') <> 'string'
          OR NEW.creation_result->>'brand_id' IS DISTINCT FROM NEW.brand_id::text
          OR jsonb_typeof(NEW.creation_result->'branch_id') <> 'string'
          OR NEW.creation_result->>'branch_id' IS DISTINCT FROM NEW.branch_id::text
          OR jsonb_typeof(NEW.creation_result->'variant_id') <> 'string'
          OR NEW.creation_result->>'variant_id' IS DISTINCT FROM NEW.variant_id::text
          OR jsonb_typeof(NEW.creation_result->'created_by_actor_id') <> 'string'
          OR NEW.creation_result->>'created_by_actor_id' IS DISTINCT FROM NEW.created_by_actor_id::text
          OR jsonb_typeof(NEW.creation_result->'creation_request_id') <> 'string'
          OR NEW.creation_result->>'creation_request_id' IS DISTINCT FROM NEW.creation_request_id
          OR jsonb_typeof(NEW.creation_result->'amount_minor') <> 'string'
          OR NEW.creation_result->>'amount_minor' IS DISTINCT FROM NEW.amount_minor::text
          OR jsonb_typeof(NEW.creation_result->'currency_code') <> 'string'
          OR NEW.creation_result->>'currency_code' IS DISTINCT FROM 'VND'
          OR jsonb_typeof(NEW.creation_result->'lifecycle_status') <> 'string'
          OR NEW.creation_result->>'lifecycle_status' IS DISTINCT FROM 'draft'
          OR jsonb_typeof(NEW.creation_result->'lock_version') <> 'number'
          OR NEW.creation_result->'lock_version' IS DISTINCT FROM '0'::jsonb
          OR jsonb_typeof(NEW.creation_result->'effective_from') <> 'string'
          OR NEW.creation_result->>'effective_from' IS DISTINCT FROM canonical_effective_from
          OR (NEW.effective_until IS NULL AND
            NEW.creation_result->'effective_until' IS DISTINCT FROM 'null'::jsonb)
          OR (NEW.effective_until IS NOT NULL AND (
            jsonb_typeof(NEW.creation_result->'effective_until') <> 'string'
            OR NEW.creation_result->>'effective_until' IS DISTINCT FROM canonical_effective_until
          ))
          OR NEW.creation_result->'submitted_at' IS DISTINCT FROM 'null'::jsonb
          OR NEW.creation_result->'published_at' IS DISTINCT FROM 'null'::jsonb
          OR NEW.creation_result->'cancelled_at' IS DISTINCT FROM 'null'::jsonb
          OR NEW.creation_result->'publication_decision_reference' IS DISTINCT FROM 'null'::jsonb THEN
          RAISE EXCEPTION 'Price creation replay evidence is inconsistent'
            USING ERRCODE = '23514', CONSTRAINT = 'catalog_price_versions_creation_integrity';
        END IF;
        RETURN NEW;
      END;
      $function$;
    SQL
  end

  def protect_actor_identity!
    execute <<~SQL
      CREATE OR REPLACE FUNCTION public.catalog_protect_price_version_history()
      RETURNS trigger LANGUAGE plpgsql VOLATILE
      SET search_path = pg_catalog, public
      AS $function$
      BEGIN
        IF NEW.organization_id IS DISTINCT FROM OLD.organization_id
          OR NEW.brand_id IS DISTINCT FROM OLD.brand_id
          OR NEW.branch_id IS DISTINCT FROM OLD.branch_id
          OR NEW.variant_id IS DISTINCT FROM OLD.variant_id
          OR NEW.created_by_actor_id IS DISTINCT FROM OLD.created_by_actor_id
          OR NEW.creation_request_id IS DISTINCT FROM OLD.creation_request_id
          OR NEW.creation_request_fingerprint IS DISTINCT FROM OLD.creation_request_fingerprint
          OR NEW.creation_result IS DISTINCT FROM OLD.creation_result THEN
          RAISE EXCEPTION 'Price creation scope, actor, and replay evidence are immutable'
            USING ERRCODE = '23514', CONSTRAINT = 'catalog_price_versions_scope_immutable';
        END IF;

        IF OLD.lifecycle_status IN ('published', 'cancelled') AND (
          NEW.amount_minor IS DISTINCT FROM OLD.amount_minor
          OR NEW.currency_code IS DISTINCT FROM OLD.currency_code
          OR NEW.effective_from IS DISTINCT FROM OLD.effective_from
          OR NEW.effective_until IS DISTINCT FROM OLD.effective_until
          OR NEW.submitted_at IS DISTINCT FROM OLD.submitted_at
          OR NEW.published_at IS DISTINCT FROM OLD.published_at
          OR NEW.publication_decision_reference IS DISTINCT FROM OLD.publication_decision_reference
        ) THEN
          RAISE EXCEPTION 'Published Price history is immutable'
            USING ERRCODE = '23514', CONSTRAINT = 'catalog_price_versions_history_immutable';
        END IF;

        IF OLD.lifecycle_status = 'published' AND NEW.lifecycle_status NOT IN ('published', 'cancelled') THEN
          RAISE EXCEPTION 'Published Price can only remain published or be cancelled'
            USING ERRCODE = '23514', CONSTRAINT = 'catalog_price_versions_transition_allowed';
        ELSIF OLD.lifecycle_status = 'cancelled' AND NEW.lifecycle_status <> 'cancelled' THEN
          RAISE EXCEPTION 'Cancelled Price is terminal'
            USING ERRCODE = '23514', CONSTRAINT = 'catalog_price_versions_transition_allowed';
        ELSIF OLD.lifecycle_status = 'draft' AND NEW.lifecycle_status NOT IN ('draft', 'submitted', 'cancelled') THEN
          RAISE EXCEPTION 'Draft Price transition is invalid'
            USING ERRCODE = '23514', CONSTRAINT = 'catalog_price_versions_transition_allowed';
        ELSIF OLD.lifecycle_status = 'submitted' AND NEW.lifecycle_status NOT IN ('submitted', 'draft', 'published', 'cancelled') THEN
          RAISE EXCEPTION 'Submitted Price transition is invalid'
            USING ERRCODE = '23514', CONSTRAINT = 'catalog_price_versions_transition_allowed';
        END IF;
        RETURN NEW;
      END;
      $function$;
    SQL
  end

  def bind_runtime_insert_to_actor!
    execute <<~SQL
      DO $migration$
      DECLARE
        definition text;
        old_guard constant text := $old$OR new_row->>'creation_request_id' IS DISTINCT FROM context_record.replay_key THEN$old$;
        new_guard constant text := $new$OR new_row->>'creation_request_id' IS DISTINCT FROM context_record.replay_key
        OR new_row->>'created_by_actor_id' IS DISTINCT FROM context_record.actor_id::text THEN$new$;
      BEGIN
        definition := pg_get_functiondef('public.catalog_guard_runtime_mutation()'::regprocedure);
        IF position(old_guard IN definition) = 0 THEN
          RAISE EXCEPTION 'Expected actor-free Price creation guard was not found';
        END IF;
        EXECUTE replace(definition, old_guard, new_guard);
      END;
      $migration$;
      REVOKE ALL ON FUNCTION public.catalog_guard_runtime_mutation() FROM PUBLIC;
    SQL
  end

  def create_actor_bound_receipt_lookup!
    execute <<~SQL
      CREATE FUNCTION public.audit_evidence_find_catalog_append_receipt(
        p_organization_id uuid,
        p_actor_id uuid,
        p_target_type varchar,
        p_target_id uuid,
        p_operation varchar,
        p_stable_attempt_key varchar
      ) RETURNS TABLE(
        event_id uuid,
        recorded_at timestamptz,
        registration_id uuid,
        producer_key varchar,
        event_type varchar,
        event_version smallint,
        stable_attempt_key varchar
      )
      LANGUAGE sql STABLE SECURITY DEFINER
      SET search_path = pg_catalog, pg_temp
      AS $function$
        SELECT
          events.id,
          events.recorded_at,
          events.registration_id,
          events.producer_key,
          events.event_type,
          events.event_version,
          events.idempotency_key
        FROM public.organization_audit_events AS events
        JOIN public.organization_audit_event_catalog AS registrations
          ON registrations.registration_id = events.registration_id
        WHERE events.organization_id = p_organization_id
          AND events.actor_user_id = p_actor_id
          AND events.producer_key = 'catalog.commercial_administration'
          AND events.target_type = p_target_type
          AND events.target_id = p_target_id
          AND events.outcome = 'succeeded'
          AND events.idempotency_key = p_stable_attempt_key
          AND events.metadata->>'operation' = p_operation
          AND events.event_version = 2
          AND registrations.producer_key = events.producer_key
          AND registrations.event_type = events.event_type
          AND registrations.event_version = events.event_version
          AND registrations.target_type = events.target_type
          AND 'succeeded' = ANY(registrations.allowed_outcomes);
      $function$;

      REVOKE ALL ON FUNCTION public.audit_evidence_find_catalog_append_receipt(
        uuid, uuid, varchar, uuid, varchar, varchar
      ) FROM PUBLIC;
    SQL
  end

  def create_actor_bound_completion!
    execute <<~SQL
      CREATE OR REPLACE FUNCTION public.catalog_complete_runtime_mutation(
        p_context_id uuid,
        p_event_id uuid
      ) RETURNS void
      LANGUAGE plpgsql VOLATILE SECURITY DEFINER
      SET search_path = pg_catalog, pg_temp
      AS $function$
      DECLARE
        context_record public.catalog_runtime_mutation_contexts%ROWTYPE;
        pending_record public.catalog_runtime_pending_audits%ROWTYPE;
        assortment_rows integer;
        menu_rows integer;
      BEGIN
        SELECT * INTO STRICT context_record
        FROM public.catalog_runtime_mutation_contexts
        WHERE id = p_context_id
          AND backend_pid = pg_backend_pid()
          AND transaction_id = txid_current();
        IF NOT public.catalog_runtime_authorization_is_current(context_record.id) THEN
          RAISE EXCEPTION 'Catalog runtime authorization is stale' USING ERRCODE = '42501';
        END IF;

        SELECT * INTO pending_record
        FROM public.catalog_runtime_pending_audits
        WHERE context_id = p_context_id;
        IF NOT FOUND THEN
          IF context_record.operation = 'price_create' AND EXISTS (
            SELECT 1
            FROM public.catalog_price_versions AS prices
            JOIN LATERAL public.audit_evidence_find_catalog_append_receipt(
              context_record.organization_id,
              context_record.actor_id,
              'catalog.price_version',
              prices.id,
              'price_create',
              'catalog.price.create/' || prices.id || '/' || prices.creation_request_id
            ) AS receipts ON receipts.event_id = p_event_id
            WHERE prices.organization_id = context_record.organization_id
              AND prices.brand_id = context_record.brand_id
              AND prices.branch_id = context_record.branch_id
              AND prices.created_by_actor_id = context_record.actor_id
              AND prices.creation_request_id = context_record.replay_key
          ) THEN
            DELETE FROM public.catalog_runtime_mutation_contexts WHERE id = p_context_id;
            RETURN;
          END IF;
          RAISE EXCEPTION 'Catalog completion requires mutation evidence or an exact actor-bound replay'
            USING ERRCODE = '42501';
        END IF;
        IF pending_record.audited OR pending_record.event_id IS DISTINCT FROM p_event_id THEN
          RAISE EXCEPTION 'Catalog mutation evidence is not bound to this Audit event'
            USING ERRCODE = '42501';
        END IF;

        SELECT
          count(*) FILTER (WHERE entry->>'table_name' = 'catalog_branch_assortments'),
          count(*) FILTER (WHERE entry->>'table_name' = 'catalog_branch_menus')
        INTO assortment_rows, menu_rows
        FROM jsonb_array_elements(pending_record.row_evidence) AS rows(entry);
        IF context_record.operation = 'assortment_upsert' THEN
          IF assortment_rows <> 1 OR menu_rows NOT IN (0, 1)
            OR pending_record.row_count <> assortment_rows + menu_rows
            OR (menu_rows = 0 AND NOT EXISTS (
              SELECT 1
              FROM public.catalog_branch_menus AS menus
              WHERE menus.organization_id = context_record.organization_id
                AND menus.brand_id = context_record.brand_id
                AND menus.branch_id = context_record.branch_id
                AND menus.publication_status = 'draft'
            )) THEN
            RAISE EXCEPTION 'Assortment audit envelope is incomplete or contains unexpected rows'
              USING ERRCODE = '42501';
          END IF;
        ELSIF pending_record.row_count <> 1 THEN
          RAISE EXCEPTION 'Catalog audit envelope must contain one exact row'
            USING ERRCODE = '42501';
        END IF;

        IF NOT public.audit_evidence_catalog_receipt_matches(
          p_event_id,
          context_record.organization_id,
          context_record.actor_id,
          context_record.session_id,
          context_record.correlation_id,
          pending_record.target_type,
          pending_record.target_id,
          pending_record.operation,
          context_record.capability,
          context_record.assurance_reference,
          context_record.role_assignment_reference,
          pending_record.registration_id,
          pending_record.producer_key,
          pending_record.event_type,
          pending_record.event_version,
          pending_record.stable_attempt_key,
          pending_record.outcome,
          context_record.id,
          pending_record.before_state_digest,
          pending_record.after_state_digest,
          pending_record.before_state::text,
          pending_record.after_state::text,
          pending_record.transaction_id
        ) THEN
          RAISE EXCEPTION 'Exact current-transaction Catalog audit evidence is required'
            USING ERRCODE = '42501';
        END IF;

        UPDATE public.catalog_runtime_pending_audits
        SET audited = true
        WHERE id = pending_record.id AND NOT audited AND event_id = p_event_id;
        IF NOT FOUND THEN
          RAISE EXCEPTION 'Catalog mutation evidence completion is one-time'
            USING ERRCODE = '42501';
        END IF;
      END;
      $function$;

      REVOKE ALL ON FUNCTION public.catalog_complete_runtime_mutation(uuid, uuid) FROM PUBLIC;
    SQL
  end
end
