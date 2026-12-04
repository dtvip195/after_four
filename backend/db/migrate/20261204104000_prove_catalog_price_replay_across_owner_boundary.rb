class ProveCatalogPriceReplayAcrossOwnerBoundary < ActiveRecord::Migration[8.1]
  OLD_OPEN_SIGNATURE = <<~SQL.squish.freeze
    public.catalog_open_runtime_mutation(
      varchar, varchar, uuid, uuid, uuid, uuid, uuid, uuid, uuid, uuid, uuid
    )
  SQL

  def up
    add_column :catalog_runtime_mutation_contexts, :replay_key, :string, limit: 200
    add_check_constraint :catalog_runtime_mutation_contexts, <<~SQL.squish,
      (
        operation = 'price_create'
        AND target_id IS NULL
        AND replay_key IS NOT NULL
        AND length(replay_key) BETWEEN 16 AND 200
        AND replay_key COLLATE "C" ~ '^[!-~]+$'
      ) OR (
        operation <> 'price_create' AND replay_key IS NULL
      )
    SQL
      name: "catalog_runtime_mutation_contexts_replay_key_exact"

    create_request_bound_open_function!
    bind_price_insert_to_request_key!
    create_exact_completion_function!
    execute "DROP FUNCTION #{OLD_OPEN_SIGNATURE}"
  end

  def down
    raise ActiveRecord::IrreversibleMigration,
      "the exact request-bound Catalog replay proof cannot be removed safely"
  end

  private

  def create_request_bound_open_function!
    execute <<~SQL
      CREATE FUNCTION public.catalog_open_runtime_mutation(
        p_operation varchar,
        p_session_secret varchar,
        p_organization_id uuid,
        p_brand_id uuid,
        p_branch_id uuid,
        p_actor_id uuid,
        p_session_id uuid,
        p_correlation_id uuid,
        p_assurance_reference uuid,
        p_role_assignment_reference uuid,
        p_target_id uuid,
        p_replay_key varchar
      ) RETURNS uuid
      LANGUAGE plpgsql VOLATILE SECURITY DEFINER
      SET search_path = pg_catalog, pg_temp
      AS $function$
      DECLARE
        context_id uuid := pg_catalog.gen_random_uuid();
        required_capability varchar;
        current_price_status varchar;
      BEGIN
        required_capability := CASE p_operation
          WHEN 'category_create' THEN 'catalog.category.manage'
          WHEN 'category_update' THEN 'catalog.category.manage'
          WHEN 'category_transition' THEN 'catalog.category.manage'
          WHEN 'product_create' THEN 'catalog.product.manage'
          WHEN 'product_update' THEN 'catalog.product.manage'
          WHEN 'variant_create' THEN 'catalog.variant.manage'
          WHEN 'variant_update' THEN 'catalog.variant.manage'
          WHEN 'variant_transition' THEN 'catalog.variant.manage'
          WHEN 'modifier_group_create' THEN 'catalog.modifier.manage'
          WHEN 'modifier_group_update' THEN 'catalog.modifier.manage'
          WHEN 'modifier_group_transition' THEN 'catalog.modifier.manage'
          WHEN 'modifier_option_create' THEN 'catalog.modifier.manage'
          WHEN 'modifier_option_update' THEN 'catalog.modifier.manage'
          WHEN 'modifier_option_transition' THEN 'catalog.modifier.manage'
          WHEN 'modifier_application_upsert' THEN 'catalog.modifier.manage'
          WHEN 'price_create' THEN 'catalog.price.manage'
          WHEN 'price_update' THEN 'catalog.price.manage'
          WHEN 'price_submit' THEN 'catalog.price.manage'
          WHEN 'price_cancel' THEN 'catalog.price.manage'
          WHEN 'assortment_upsert' THEN 'catalog.branch_assortment.manage'
          WHEN 'menu_publish' THEN 'catalog.branch_menu.publish'
          ELSE NULL
        END;
        IF required_capability IS NULL THEN
          RAISE EXCEPTION 'Catalog runtime operation is not approved'
            USING ERRCODE = '42501';
        END IF;
        IF (p_operation = 'price_create') IS DISTINCT FROM (p_replay_key IS NOT NULL)
          OR (p_operation = 'price_create' AND (
            p_target_id IS NOT NULL
            OR length(p_replay_key) NOT BETWEEN 16 AND 200
            OR p_replay_key COLLATE "C" !~ '^[!-~]+$'
          )) THEN
          RAISE EXCEPTION 'Price creation requires one exact replay key'
            USING ERRCODE = '42501';
        END IF;

        IF p_operation = 'price_cancel' THEN
          SELECT lifecycle_status INTO current_price_status
          FROM public.catalog_price_versions
          WHERE id = p_target_id
            AND organization_id = p_organization_id
            AND brand_id = p_brand_id
            AND branch_id = p_branch_id;
          IF current_price_status = 'published' THEN
            RAISE EXCEPTION 'Published Price cancellation authority remains unresolved'
              USING ERRCODE = '42501';
          END IF;
        END IF;

        IF NOT EXISTS (
          SELECT 1
          FROM public.authentication_sessions AS sessions
          JOIN public.users AS users ON users.id = sessions.user_id
          WHERE sessions.id = p_session_id
            AND sessions.user_id = p_actor_id
            AND sessions.secret_verifier_digest = encode(
              sha256(convert_to(p_session_secret, 'UTF8')),
              'hex'
            )
            AND sessions.revoked_at IS NULL
            AND statement_timestamp() < sessions.idle_expires_at
            AND statement_timestamp() < sessions.absolute_expires_at
            AND users.organization_id = p_organization_id
            AND users.status = 'active'
        ) THEN
          RAISE EXCEPTION 'Verified live Session is required for Catalog mutation'
            USING ERRCODE = '42501';
        END IF;

        IF NOT EXISTS (
          SELECT 1
          FROM public.role_assignments
          WHERE id = p_role_assignment_reference
            AND user_id = p_actor_id
            AND organization_id = p_organization_id
            AND role_code = 'owner'
            AND brand_id IS NULL
            AND branch_id IS NULL
            AND effective_from <= statement_timestamp()
            AND (effective_until IS NULL OR effective_until > statement_timestamp())
            AND terminated_at IS NULL
        ) THEN
          RAISE EXCEPTION 'Effective Organization Owner role is required for Catalog mutation'
            USING ERRCODE = '42501';
        END IF;

        IF NOT EXISTS (
          SELECT 1
          FROM public.session_mfa_assurances
          WHERE id = p_assurance_reference
            AND session_id = p_session_id
            AND user_id = p_actor_id
            AND organization_id = p_organization_id
            AND branch_id IS NULL
            AND action_code = required_capability
            AND verified_at <= statement_timestamp()
            AND expires_at > statement_timestamp()
            AND invalidated_at IS NULL
        ) THEN
          RAISE EXCEPTION 'Exact active MFA assurance is required for Catalog mutation'
            USING ERRCODE = '42501';
        END IF;

        IF NOT EXISTS (
          SELECT 1 FROM public.brands
          WHERE id = p_brand_id AND organization_id = p_organization_id
        ) OR (p_branch_id IS NOT NULL AND NOT EXISTS (
          SELECT 1 FROM public.branches
          WHERE id = p_branch_id AND brand_id = p_brand_id
        )) THEN
          RAISE EXCEPTION 'Catalog mutation scope is invalid'
            USING ERRCODE = '42501';
        END IF;

        INSERT INTO public.catalog_runtime_mutation_contexts (
          id, backend_pid, transaction_id, operation, capability,
          organization_id, brand_id, branch_id, actor_id, session_id,
          correlation_id, assurance_reference, role_assignment_reference,
          target_id, replay_key, opened_at
        ) VALUES (
          context_id, pg_backend_pid(), txid_current(), p_operation, required_capability,
          p_organization_id, p_brand_id, p_branch_id, p_actor_id, p_session_id,
          p_correlation_id, p_assurance_reference, p_role_assignment_reference,
          p_target_id, p_replay_key, statement_timestamp()
        );
        RETURN context_id;
      END;
      $function$;

      REVOKE ALL ON FUNCTION public.catalog_open_runtime_mutation(
        varchar, varchar, uuid, uuid, uuid, uuid, uuid, uuid, uuid, uuid, uuid, varchar
      ) FROM PUBLIC;
    SQL
  end

  def bind_price_insert_to_request_key!
    execute <<~SQL
      DO $migration$
      DECLARE
        definition text;
        old_guard constant text := $old$OR new_row->>'publication_decision_reference' IS NOT NULL THEN$old$;
        new_guard constant text := $new$OR new_row->>'publication_decision_reference' IS NOT NULL
        OR new_row->>'creation_request_id' IS DISTINCT FROM context_record.replay_key THEN$new$;
      BEGIN
        definition := pg_get_functiondef(
          'public.catalog_guard_runtime_mutation()'::regprocedure
        );
        IF position(old_guard IN definition) = 0 THEN
          RAISE EXCEPTION 'Expected Price creation guard definition was not found';
        END IF;
        definition := replace(definition, old_guard, new_guard);
        definition := replace(
          definition,
          E'IF primary_mutation THEN\n    INSERT INTO public.catalog_runtime_pending_audits',
          E'IF primary_mutation AND EXISTS (\n' ||
            E'    SELECT 1 FROM public.catalog_runtime_pending_audits\n' ||
            E'    WHERE context_id = context_record.id\n' ||
            E'  ) THEN\n' ||
            E'    RAISE EXCEPTION ''Duplicate Catalog primary row mutation is forbidden''\n' ||
            E'      USING ERRCODE = ''42501'';\n' ||
            E'  END IF;\n\n' ||
            E'  IF primary_mutation THEN\n' ||
            E'    INSERT INTO public.catalog_runtime_pending_audits'
        );
        EXECUTE definition;
      END;
      $migration$;

      REVOKE ALL ON FUNCTION public.catalog_guard_runtime_mutation() FROM PUBLIC;
    SQL
  end

  def create_exact_completion_function!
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
              AND prices.creation_request_id = context_record.replay_key
          ) THEN
            DELETE FROM public.catalog_runtime_mutation_contexts WHERE id = p_context_id;
            RETURN;
          END IF;
          RAISE EXCEPTION 'Catalog completion requires mutation evidence or an exact database-proven replay'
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
        SET audited = true, event_id = p_event_id
        WHERE id = pending_record.id AND NOT audited AND event_id IS NULL;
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
