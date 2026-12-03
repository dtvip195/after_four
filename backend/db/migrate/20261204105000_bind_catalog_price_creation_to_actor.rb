class BindCatalogPriceCreationToActor < ActiveRecord::Migration[8.1]
  def up
    add_column :catalog_price_versions, :created_by_actor_id, :uuid
    backfill_actor_identity!
    change_column_null :catalog_price_versions, :created_by_actor_id, false
    add_foreign_key :catalog_price_versions, :users,
      column: [ :created_by_actor_id, :organization_id ],
      primary_key: [ :id, :organization_id ],
      on_delete: :restrict,
      name: "fk_catalog_price_versions_actor_organization"
    remove_index :catalog_price_versions, name: "uq_catalog_price_versions_creation_request"
    add_index :catalog_price_versions,
      [ :organization_id, :created_by_actor_id, :creation_request_id ],
      unique: true,
      name: "uq_catalog_price_versions_actor_creation_request"

    rebuild_replay_evidence!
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

  def backfill_actor_identity!
    execute <<~SQL
      UPDATE public.catalog_price_versions AS prices
      SET created_by_actor_id = evidence.actor_user_id
      FROM (
        SELECT events.target_id, min(events.actor_user_id::text)::uuid AS actor_user_id
        FROM public.organization_audit_events AS events
        WHERE events.producer_key = 'catalog.commercial_administration'
          AND events.event_version = 2
          AND events.target_type = 'catalog.price_version'
          AND events.outcome = 'succeeded'
          AND events.metadata->>'operation' = 'price_create'
        GROUP BY events.target_id
        HAVING count(DISTINCT events.actor_user_id) = 1
      ) AS evidence
      WHERE evidence.target_id = prices.id;

      DO $migration$
      BEGIN
        IF EXISTS (
          SELECT 1 FROM public.catalog_price_versions WHERE created_by_actor_id IS NULL
        ) THEN
          RAISE EXCEPTION
            'Price actor backfill requires one exact preexisting Catalog creation event per Price';
        END IF;
      END;
      $migration$;
    SQL
  end

  def rebuild_replay_evidence!
    execute <<~SQL
      UPDATE public.catalog_price_versions
      SET creation_request_fingerprint = encode(
            sha256(convert_to(
              concat_ws(chr(31),
                amount_minor::text,
                branch_id::text,
                brand_id::text,
                created_by_actor_id::text,
                to_char(effective_from AT TIME ZONE 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS.US"Z"'),
                COALESCE(
                  to_char(effective_until AT TIME ZONE 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS.US"Z"'),
                  '<null>'
                ),
                organization_id::text,
                variant_id::text
              ),
              'UTF8'
            )),
            'hex'
          ),
          creation_result = jsonb_build_object(
            'id', id,
            'organization_id', organization_id,
            'brand_id', brand_id,
            'branch_id', branch_id,
            'variant_id', variant_id,
            'created_by_actor_id', created_by_actor_id,
            'creation_request_id', creation_request_id,
            'amount_minor', amount_minor::text,
            'currency_code', 'VND',
            'lifecycle_status', 'draft',
            'effective_from',
              to_char(effective_from AT TIME ZONE 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS.US"Z"'),
            'effective_until', CASE
              WHEN effective_until IS NULL THEN NULL
              ELSE to_char(effective_until AT TIME ZONE 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS.US"Z"')
            END,
            'submitted_at', NULL,
            'published_at', NULL,
            'cancelled_at', NULL,
            'publication_decision_reference', NULL,
            'lock_version', 0
          );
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
