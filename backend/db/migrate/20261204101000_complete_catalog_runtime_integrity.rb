class CompleteCatalogRuntimeIntegrity < ActiveRecord::Migration[8.1]
  GUARDED_TABLES = %w[
    categories products product_variants catalog_modifier_groups catalog_modifier_options
    catalog_modifier_applications catalog_price_versions catalog_branch_assortments catalog_branch_menus
  ].freeze

  def up
    add_column :catalog_runtime_pending_audits, :row_evidence, :jsonb,
      null: false, default: []
    add_column :catalog_runtime_pending_audits, :row_count, :integer,
      null: false, default: 0
    add_check_constraint :catalog_runtime_pending_audits,
      "jsonb_typeof(row_evidence) = 'array' AND row_count = jsonb_array_length(row_evidence)",
      name: "catalog_runtime_pending_audits_row_envelope_valid"

    create_price_integrity_functions!
    create_mutation_envelope_function!
    create_completion_function!
    install_price_integrity_trigger!
  end

  def down
    raise ActiveRecord::IrreversibleMigration,
      "complete Catalog mutation envelopes and immutable Price replay evidence cannot be removed safely"
  end

  private

  def create_price_integrity_functions!
    execute <<~SQL
      CREATE FUNCTION public.catalog_validate_price_creation_integrity()
      RETURNS trigger
      LANGUAGE plpgsql VOLATILE
      SET search_path = pg_catalog, pg_temp
      AS $function$
      DECLARE
        expected_fingerprint varchar;
        actual_keys text[];
        expected_keys constant text[] := ARRAY[
          'amount_minor', 'branch_id', 'brand_id', 'cancelled_at', 'creation_request_id',
          'currency_code', 'effective_from', 'effective_until', 'id', 'lifecycle_status',
          'lock_version', 'organization_id', 'publication_decision_reference', 'published_at',
          'submitted_at', 'variant_id'
        ];
      BEGIN
        expected_fingerprint := encode(
          sha256(convert_to(
            concat_ws(chr(31),
              NEW.amount_minor::text,
              NEW.branch_id::text,
              NEW.brand_id::text,
              to_char(NEW.effective_from AT TIME ZONE 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS.US"Z"'),
              COALESCE(
                to_char(NEW.effective_until AT TIME ZONE 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS.US"Z"'),
                '<null>'
              ),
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
          OR NEW.creation_result->>'id' IS DISTINCT FROM NEW.id::text
          OR NEW.creation_result->>'organization_id' IS DISTINCT FROM NEW.organization_id::text
          OR NEW.creation_result->>'brand_id' IS DISTINCT FROM NEW.brand_id::text
          OR NEW.creation_result->>'branch_id' IS DISTINCT FROM NEW.branch_id::text
          OR NEW.creation_result->>'variant_id' IS DISTINCT FROM NEW.variant_id::text
          OR NEW.creation_result->>'creation_request_id' IS DISTINCT FROM NEW.creation_request_id
          OR NEW.creation_result->>'amount_minor' IS DISTINCT FROM NEW.amount_minor::text
          OR NEW.creation_result->>'currency_code' IS DISTINCT FROM 'VND'
          OR NEW.creation_result->>'lifecycle_status' IS DISTINCT FROM 'draft'
          OR NEW.creation_result->>'lock_version' IS DISTINCT FROM '0'
          OR (NEW.creation_result->>'effective_from')::timestamptz IS DISTINCT FROM NEW.effective_from
          OR (NEW.effective_until IS NULL
            AND NEW.creation_result->'effective_until' IS DISTINCT FROM 'null'::jsonb)
          OR (NEW.effective_until IS NOT NULL
            AND (NEW.creation_result->>'effective_until')::timestamptz IS DISTINCT FROM NEW.effective_until)
          OR NEW.creation_result->'submitted_at' IS DISTINCT FROM 'null'::jsonb
          OR NEW.creation_result->'published_at' IS DISTINCT FROM 'null'::jsonb
          OR NEW.creation_result->'cancelled_at' IS DISTINCT FROM 'null'::jsonb
          OR NEW.creation_result->'publication_decision_reference' IS DISTINCT FROM 'null'::jsonb THEN
          RAISE EXCEPTION 'Price creation replay evidence is inconsistent'
            USING ERRCODE = '23514', CONSTRAINT = 'catalog_price_versions_creation_integrity';
        END IF;
        RETURN NEW;
      EXCEPTION
        WHEN invalid_datetime_format OR datetime_field_overflow THEN
          RAISE EXCEPTION 'Price creation replay evidence contains invalid time values'
            USING ERRCODE = '23514', CONSTRAINT = 'catalog_price_versions_creation_integrity';
      END;
      $function$;

      CREATE OR REPLACE FUNCTION public.catalog_protect_price_version_history()
      RETURNS trigger LANGUAGE plpgsql VOLATILE
      SET search_path = pg_catalog, public
      AS $function$
      BEGIN
        IF NEW.organization_id IS DISTINCT FROM OLD.organization_id
          OR NEW.brand_id IS DISTINCT FROM OLD.brand_id
          OR NEW.branch_id IS DISTINCT FROM OLD.branch_id
          OR NEW.variant_id IS DISTINCT FROM OLD.variant_id
          OR NEW.creation_request_id IS DISTINCT FROM OLD.creation_request_id
          OR NEW.creation_request_fingerprint IS DISTINCT FROM OLD.creation_request_fingerprint
          OR NEW.creation_result IS DISTINCT FROM OLD.creation_result THEN
          RAISE EXCEPTION 'Price creation scope and replay evidence are immutable'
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

  def create_mutation_envelope_function!
    execute <<~SQL
      CREATE OR REPLACE FUNCTION public.catalog_capture_runtime_mutation_evidence()
      RETURNS trigger
      LANGUAGE plpgsql VOLATILE SECURITY DEFINER
      SET search_path = pg_catalog, pg_temp
      AS $function$
      DECLARE
        table_owner varchar;
        context_record public.catalog_runtime_mutation_contexts%ROWTYPE;
        pending_record public.catalog_runtime_pending_audits%ROWTYPE;
        registration_record record;
        row_target_type varchar;
        row_target_id uuid := (to_jsonb(NEW)->>'id')::uuid;
        old_state jsonb;
        new_state jsonb;
        row_entry jsonb;
        complete_rows jsonb;
        before_envelope jsonb;
        after_envelope jsonb;
        stable_key varchar;
      BEGIN
        SELECT roles.rolname INTO table_owner
        FROM pg_class AS tables
        JOIN pg_roles AS roles ON roles.oid = tables.relowner
        WHERE tables.oid = TG_RELID;
        IF session_user = table_owner OR pg_has_role(session_user, table_owner, 'MEMBER') THEN
          RETURN NEW;
        END IF;

        SELECT * INTO STRICT context_record
        FROM public.catalog_runtime_mutation_contexts
        WHERE backend_pid = pg_backend_pid() AND transaction_id = txid_current();
        SELECT * INTO STRICT pending_record
        FROM public.catalog_runtime_pending_audits
        WHERE context_id = context_record.id;

        row_target_type := CASE TG_TABLE_NAME
          WHEN 'categories' THEN 'catalog.category'
          WHEN 'products' THEN 'catalog.product'
          WHEN 'product_variants' THEN 'catalog.variant'
          WHEN 'catalog_modifier_groups' THEN 'catalog.modifier_group'
          WHEN 'catalog_modifier_options' THEN 'catalog.modifier_option'
          WHEN 'catalog_modifier_applications' THEN 'catalog.modifier_application'
          WHEN 'catalog_price_versions' THEN 'catalog.price_version'
          WHEN 'catalog_branch_assortments' THEN 'catalog.branch_assortment'
          WHEN 'catalog_branch_menus' THEN 'catalog.branch_menu'
          ELSE NULL
        END;
        IF row_target_type IS NULL THEN
          RAISE EXCEPTION 'Catalog mutation evidence table is unsupported' USING ERRCODE = '42501';
        END IF;
        IF EXISTS (
          SELECT 1 FROM jsonb_array_elements(pending_record.row_evidence) AS entries(entry)
          WHERE entries.entry->>'table_name' = TG_TABLE_NAME
            AND entries.entry->>'target_id' = row_target_id::text
        ) THEN
          RAISE EXCEPTION 'Duplicate Catalog row mutation evidence is forbidden' USING ERRCODE = '42501';
        END IF;

        IF context_record.operation = 'assortment_upsert' THEN
          IF pending_record.row_count >= 2
            OR TG_TABLE_NAME NOT IN ('catalog_branch_assortments', 'catalog_branch_menus')
            OR (TG_TABLE_NAME = 'catalog_branch_assortments' AND row_target_id <> pending_record.target_id)
            OR (TG_TABLE_NAME = 'catalog_branch_menus' AND (to_jsonb(NEW)->>'branch_id')::uuid
              IS DISTINCT FROM context_record.branch_id) THEN
            RAISE EXCEPTION 'Invalid Assortment mutation row set' USING ERRCODE = '42501';
          END IF;
        ELSIF pending_record.row_count <> 0
          OR row_target_type <> pending_record.target_type
          OR row_target_id <> pending_record.target_id THEN
          RAISE EXCEPTION 'Catalog operation may mutate only its exact target row' USING ERRCODE = '42501';
        END IF;

        old_state := CASE WHEN TG_OP = 'INSERT' THEN 'null'::jsonb ELSE
          to_jsonb(OLD) - ARRAY['created_at', 'updated_at']::text[]
        END;
        new_state := to_jsonb(NEW) - ARRAY['created_at', 'updated_at']::text[];
        row_entry := jsonb_build_object(
          'table_name', TG_TABLE_NAME,
          'target_type', row_target_type,
          'target_id', row_target_id,
          'before_state', old_state,
          'after_state', new_state
        );
        complete_rows := pending_record.row_evidence || jsonb_build_array(row_entry);

        SELECT jsonb_agg(
          jsonb_build_object(
            'table_name', entry->>'table_name',
            'target_type', entry->>'target_type',
            'target_id', entry->>'target_id',
            'state', entry->'before_state'
          ) ORDER BY entry->>'table_name', entry->>'target_id'
        ) INTO before_envelope
        FROM jsonb_array_elements(complete_rows) AS rows(entry);
        SELECT jsonb_agg(
          jsonb_build_object(
            'table_name', entry->>'table_name',
            'target_type', entry->>'target_type',
            'target_id', entry->>'target_id',
            'state', entry->'after_state'
          ) ORDER BY entry->>'table_name', entry->>'target_id'
        ) INTO after_envelope
        FROM jsonb_array_elements(complete_rows) AS rows(entry);

        IF context_record.operation = 'price_create' THEN
          stable_key := 'catalog.price.create/' || pending_record.target_id || '/' ||
            (to_jsonb(NEW)->>'creation_request_id');
        ELSIF NOT EXISTS (
          SELECT 1
          FROM jsonb_array_elements(complete_rows) AS evidence(entry)
          WHERE evidence.entry->'before_state' IS DISTINCT FROM evidence.entry->'after_state'
        ) THEN
          stable_key := 'catalog.' || context_record.operation || '/' || pending_record.target_id ||
            '/noop/' || context_record.id;
        ELSE
          SELECT 'catalog.' || context_record.operation || '/' || pending_record.target_id || '/' ||
            COALESCE(evidence.entry->'after_state'->>'lock_version', '0')
          INTO stable_key
          FROM jsonb_array_elements(complete_rows) AS evidence(entry)
          WHERE evidence.entry->>'target_id' = pending_record.target_id::text;
        END IF;

        SELECT * INTO STRICT registration_record
        FROM public.audit_evidence_catalog_registration(pending_record.target_type);

        UPDATE public.catalog_runtime_pending_audits
        SET transaction_id = context_record.transaction_id,
            registration_id = registration_record.registration_id,
            producer_key = registration_record.producer_key,
            event_type = registration_record.event_type,
            event_version = registration_record.event_version,
            outcome = 'succeeded',
            stable_attempt_key = stable_key,
            row_evidence = complete_rows,
            row_count = jsonb_array_length(complete_rows),
            before_state = before_envelope,
            before_state_digest = encode(sha256(convert_to(before_envelope::text, 'UTF8')), 'hex'),
            after_state = after_envelope,
            after_state_digest = encode(sha256(convert_to(after_envelope::text, 'UTF8')), 'hex')
        WHERE id = pending_record.id AND NOT audited AND event_id IS NULL;
        IF NOT FOUND THEN
          RAISE EXCEPTION 'Catalog mutation evidence cannot be extended' USING ERRCODE = '42501';
        END IF;
        RETURN NEW;
      EXCEPTION
        WHEN no_data_found OR too_many_rows THEN
          RAISE EXCEPTION 'Every Catalog row mutation requires one exact evidence envelope'
            USING ERRCODE = '42501';
      END;
      $function$;
    SQL
  end

  def create_completion_function!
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
              'catalog.price_version',
              prices.id,
              'price_create',
              'catalog.price.create/' || prices.id || '/' || prices.creation_request_id
            ) AS receipts ON receipts.event_id = p_event_id
            WHERE prices.organization_id = context_record.organization_id
              AND prices.brand_id = context_record.brand_id
              AND prices.branch_id = context_record.branch_id
          ) THEN
            DELETE FROM public.catalog_runtime_mutation_contexts WHERE id = p_context_id;
            RETURN;
          END IF;
          RAISE EXCEPTION 'Catalog completion requires mutation evidence or a database-proven replay'
            USING ERRCODE = '42501';
        END IF;
        IF pending_record.audited OR pending_record.event_id IS NOT NULL THEN
          RAISE EXCEPTION 'Catalog mutation evidence was already completed' USING ERRCODE = '42501';
        END IF;

        SELECT
          count(*) FILTER (WHERE entry->>'table_name' = 'catalog_branch_assortments'),
          count(*) FILTER (WHERE entry->>'table_name' = 'catalog_branch_menus')
        INTO assortment_rows, menu_rows
        FROM jsonb_array_elements(pending_record.row_evidence) AS rows(entry);
        IF context_record.operation = 'assortment_upsert' THEN
          IF assortment_rows <> 1 OR menu_rows NOT IN (0, 1)
            OR pending_record.row_count <> assortment_rows + menu_rows THEN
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
        SET audited = true, event_id = p_event_id
        WHERE id = pending_record.id AND NOT audited AND event_id IS NULL;
        IF NOT FOUND THEN
          RAISE EXCEPTION 'Catalog mutation evidence completion is one-time'
            USING ERRCODE = '42501';
        END IF;
      END;
      $function$;
    SQL
  end

  def install_price_integrity_trigger!
    execute <<~SQL
      DROP TRIGGER IF EXISTS catalog_price_versions_creation_integrity
        ON public.catalog_price_versions;
      CREATE TRIGGER catalog_price_versions_creation_integrity
      BEFORE INSERT ON public.catalog_price_versions
      FOR EACH ROW EXECUTE FUNCTION public.catalog_validate_price_creation_integrity();
    SQL
  end
end
