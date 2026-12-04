class GuardCatalogRuntimeMutations < ActiveRecord::Migration[8.1]
  GUARDED_TABLES = %w[
    categories products product_variants catalog_modifier_groups catalog_modifier_options
    catalog_modifier_applications catalog_price_versions catalog_branch_assortments catalog_branch_menus
  ].freeze

  def up
    create_runtime_evidence_tables!
    create_runtime_boundary_functions!
    create_runtime_guard_triggers!
  end

  def down
    GUARDED_TABLES.each do |table|
      execute "DROP TRIGGER IF EXISTS catalog_runtime_mutation_guard ON public.#{table}"
    end
    execute "DROP TRIGGER IF EXISTS catalog_runtime_audit_required ON public.catalog_runtime_pending_audits"
    execute "DROP FUNCTION IF EXISTS public.catalog_require_runtime_audit()"
    execute "DROP FUNCTION IF EXISTS public.catalog_complete_runtime_mutation(uuid, uuid)"
    execute <<~SQL
      DROP FUNCTION IF EXISTS public.catalog_guard_runtime_mutation();
      DROP FUNCTION IF EXISTS public.catalog_open_runtime_mutation(
        varchar, varchar, uuid, uuid, uuid, uuid, uuid, uuid, uuid, uuid, uuid
      );
    SQL
    drop_table :catalog_runtime_pending_audits
    drop_table :catalog_runtime_mutation_contexts
  end

  private

  def create_runtime_evidence_tables!
    create_table :catalog_runtime_mutation_contexts, id: :uuid do |table|
      table.integer :backend_pid, null: false
      table.bigint :transaction_id, null: false
      table.string :operation, null: false, limit: 64
      table.string :capability, null: false, limit: 120
      table.uuid :organization_id, null: false
      table.uuid :brand_id, null: false
      table.uuid :branch_id
      table.uuid :actor_id, null: false
      table.uuid :session_id, null: false
      table.uuid :correlation_id, null: false
      table.uuid :assurance_reference, null: false
      table.uuid :role_assignment_reference, null: false
      table.uuid :target_id
      table.datetime :opened_at, null: false
    end
    add_index :catalog_runtime_mutation_contexts, [ :backend_pid, :transaction_id ],
      unique: true, name: "uq_catalog_runtime_mutation_transaction"

    create_table :catalog_runtime_pending_audits, id: :uuid do |table|
      table.uuid :context_id, null: false
      table.string :operation, null: false, limit: 64
      table.string :target_type, null: false, limit: 120
      table.uuid :target_id, null: false
      table.boolean :audited, null: false, default: false
      table.uuid :event_id
    end
    add_index :catalog_runtime_pending_audits, :context_id,
      unique: true, name: "uq_catalog_runtime_pending_audit_context"
  end

  def create_runtime_boundary_functions!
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
        p_target_id uuid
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
          target_id, opened_at
        ) VALUES (
          context_id, pg_backend_pid(), txid_current(), p_operation, required_capability,
          p_organization_id, p_brand_id, p_branch_id, p_actor_id, p_session_id,
          p_correlation_id, p_assurance_reference, p_role_assignment_reference,
          p_target_id, statement_timestamp()
        );
        RETURN context_id;
      END;
      $function$;

      CREATE FUNCTION public.catalog_guard_runtime_mutation()
      RETURNS trigger
      LANGUAGE plpgsql VOLATILE SECURITY DEFINER
      SET search_path = pg_catalog, pg_temp
      AS $function$
      DECLARE
        table_owner varchar;
        context_record public.catalog_runtime_mutation_contexts%ROWTYPE;
        new_row jsonb := to_jsonb(NEW);
        old_row jsonb := CASE WHEN TG_OP = 'UPDATE' THEN to_jsonb(OLD) ELSE '{}'::jsonb END;
        changed_keys text[];
        allowed_keys text[];
        row_brand uuid;
        row_organization uuid;
        row_branch uuid;
        target_type varchar;
        primary_mutation boolean := true;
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

        row_brand := (new_row->>'brand_id')::uuid;
        row_organization := CASE
          WHEN new_row ? 'organization_id' THEN (new_row->>'organization_id')::uuid
          ELSE (SELECT organization_id FROM public.brands WHERE id = row_brand)
        END;
        row_branch := CASE WHEN new_row ? 'branch_id' THEN (new_row->>'branch_id')::uuid ELSE NULL END;
        IF row_organization IS DISTINCT FROM context_record.organization_id
          OR row_brand IS DISTINCT FROM context_record.brand_id
          OR row_branch IS DISTINCT FROM context_record.branch_id THEN
          RAISE EXCEPTION 'Catalog runtime mutation scope mismatch' USING ERRCODE = '42501';
        END IF;
        IF context_record.target_id IS NOT NULL
          AND context_record.target_id IS DISTINCT FROM (new_row->>'id')::uuid THEN
          RAISE EXCEPTION 'Catalog runtime mutation target mismatch' USING ERRCODE = '42501';
        END IF;

        IF TG_OP = 'UPDATE' THEN
          SELECT coalesce(array_agg(key), ARRAY[]::text[]) INTO changed_keys
          FROM jsonb_each(new_row)
          WHERE value IS DISTINCT FROM old_row->key;
        END IF;

        CASE context_record.operation
          WHEN 'category_create' THEN
            IF TG_TABLE_NAME <> 'categories' OR TG_OP <> 'INSERT' OR new_row->>'lifecycle_status' <> 'draft' THEN
              RAISE EXCEPTION 'Invalid Category create boundary' USING ERRCODE = '42501';
            END IF;
            target_type := 'catalog.category';
          WHEN 'category_update' THEN
            allowed_keys := ARRAY['name', 'position', 'lock_version', 'updated_at'];
            IF TG_TABLE_NAME <> 'categories' OR TG_OP <> 'UPDATE' OR NOT changed_keys <@ allowed_keys THEN
              RAISE EXCEPTION 'Invalid Category update boundary' USING ERRCODE = '42501';
            END IF;
            target_type := 'catalog.category';
          WHEN 'category_transition' THEN
            allowed_keys := ARRAY['lifecycle_status', 'lock_version', 'updated_at'];
            IF TG_TABLE_NAME <> 'categories' OR TG_OP <> 'UPDATE' OR NOT changed_keys <@ allowed_keys THEN
              RAISE EXCEPTION 'Invalid Category transition boundary' USING ERRCODE = '42501';
            END IF;
            target_type := 'catalog.category';
          WHEN 'product_create' THEN
            IF TG_TABLE_NAME <> 'products' OR TG_OP <> 'INSERT' OR new_row->>'lifecycle_status' <> 'draft' THEN
              RAISE EXCEPTION 'Invalid Product create boundary' USING ERRCODE = '42501';
            END IF;
            target_type := 'catalog.product';
          WHEN 'product_update' THEN
            allowed_keys := ARRAY['name', 'description', 'lock_version', 'updated_at'];
            IF TG_TABLE_NAME <> 'products' OR TG_OP <> 'UPDATE' OR NOT changed_keys <@ allowed_keys THEN
              RAISE EXCEPTION 'Invalid Product update boundary' USING ERRCODE = '42501';
            END IF;
            target_type := 'catalog.product';
          WHEN 'variant_create' THEN
            IF TG_TABLE_NAME <> 'product_variants' OR TG_OP <> 'INSERT'
              OR new_row->>'lifecycle_status' <> 'draft' OR (new_row->>'is_default')::boolean THEN
              RAISE EXCEPTION 'Invalid Variant create boundary' USING ERRCODE = '42501';
            END IF;
            target_type := 'catalog.variant';
          WHEN 'variant_update' THEN
            allowed_keys := ARRAY['name', 'position', 'customer_visible', 'lock_version', 'updated_at'];
            IF TG_TABLE_NAME <> 'product_variants' OR TG_OP <> 'UPDATE' OR NOT changed_keys <@ allowed_keys THEN
              RAISE EXCEPTION 'Invalid Variant update boundary' USING ERRCODE = '42501';
            END IF;
            target_type := 'catalog.variant';
          WHEN 'variant_transition' THEN
            allowed_keys := ARRAY['lifecycle_status', 'lock_version', 'updated_at'];
            IF TG_TABLE_NAME <> 'product_variants' OR TG_OP <> 'UPDATE' OR NOT changed_keys <@ allowed_keys THEN
              RAISE EXCEPTION 'Invalid Variant transition boundary' USING ERRCODE = '42501';
            END IF;
            target_type := 'catalog.variant';
          WHEN 'modifier_group_create' THEN
            IF TG_TABLE_NAME <> 'catalog_modifier_groups' OR TG_OP <> 'INSERT'
              OR new_row->>'lifecycle_status' <> 'draft' THEN
              RAISE EXCEPTION 'Invalid Modifier Group create boundary' USING ERRCODE = '42501';
            END IF;
            target_type := 'catalog.modifier_group';
          WHEN 'modifier_group_update' THEN
            allowed_keys := ARRAY['name', 'minimum_selections', 'maximum_selections', 'position', 'lock_version', 'updated_at'];
            IF TG_TABLE_NAME <> 'catalog_modifier_groups' OR TG_OP <> 'UPDATE' OR NOT changed_keys <@ allowed_keys THEN
              RAISE EXCEPTION 'Invalid Modifier Group update boundary' USING ERRCODE = '42501';
            END IF;
            target_type := 'catalog.modifier_group';
          WHEN 'modifier_group_transition' THEN
            allowed_keys := ARRAY['lifecycle_status', 'lock_version', 'updated_at'];
            IF TG_TABLE_NAME <> 'catalog_modifier_groups' OR TG_OP <> 'UPDATE' OR NOT changed_keys <@ allowed_keys THEN
              RAISE EXCEPTION 'Invalid Modifier Group transition boundary' USING ERRCODE = '42501';
            END IF;
            target_type := 'catalog.modifier_group';
          WHEN 'modifier_option_create' THEN
            IF TG_TABLE_NAME <> 'catalog_modifier_options' OR TG_OP <> 'INSERT'
              OR new_row->>'lifecycle_status' <> 'draft' THEN
              RAISE EXCEPTION 'Invalid Modifier Option create boundary' USING ERRCODE = '42501';
            END IF;
            target_type := 'catalog.modifier_option';
          WHEN 'modifier_option_update' THEN
            allowed_keys := ARRAY['name', 'position', 'lock_version', 'updated_at'];
            IF TG_TABLE_NAME <> 'catalog_modifier_options' OR TG_OP <> 'UPDATE' OR NOT changed_keys <@ allowed_keys THEN
              RAISE EXCEPTION 'Invalid Modifier Option update boundary' USING ERRCODE = '42501';
            END IF;
            target_type := 'catalog.modifier_option';
          WHEN 'modifier_option_transition' THEN
            allowed_keys := ARRAY['lifecycle_status', 'lock_version', 'updated_at'];
            IF TG_TABLE_NAME <> 'catalog_modifier_options' OR TG_OP <> 'UPDATE' OR NOT changed_keys <@ allowed_keys THEN
              RAISE EXCEPTION 'Invalid Modifier Option transition boundary' USING ERRCODE = '42501';
            END IF;
            target_type := 'catalog.modifier_option';
          WHEN 'modifier_application_upsert' THEN
            allowed_keys := ARRAY['enabled', 'position', 'lock_version', 'updated_at'];
            IF TG_TABLE_NAME <> 'catalog_modifier_applications'
              OR (TG_OP = 'UPDATE' AND NOT changed_keys <@ allowed_keys) THEN
              RAISE EXCEPTION 'Invalid Modifier Application boundary' USING ERRCODE = '42501';
            END IF;
            target_type := 'catalog.modifier_application';
          WHEN 'price_create' THEN
            IF TG_TABLE_NAME <> 'catalog_price_versions' OR TG_OP <> 'INSERT'
              OR new_row->>'lifecycle_status' <> 'draft'
              OR new_row->>'submitted_at' IS NOT NULL
              OR new_row->>'published_at' IS NOT NULL
              OR new_row->>'publication_decision_reference' IS NOT NULL THEN
              RAISE EXCEPTION 'Invalid Price create boundary' USING ERRCODE = '42501';
            END IF;
            target_type := 'catalog.price_version';
          WHEN 'price_update' THEN
            allowed_keys := ARRAY['amount_minor', 'effective_from', 'effective_until', 'lock_version', 'updated_at'];
            IF TG_TABLE_NAME <> 'catalog_price_versions' OR TG_OP <> 'UPDATE'
              OR old_row->>'lifecycle_status' <> 'draft' OR NOT changed_keys <@ allowed_keys THEN
              RAISE EXCEPTION 'Invalid Price update boundary' USING ERRCODE = '42501';
            END IF;
            target_type := 'catalog.price_version';
          WHEN 'price_submit' THEN
            allowed_keys := ARRAY['lifecycle_status', 'submitted_at', 'lock_version', 'updated_at'];
            IF TG_TABLE_NAME <> 'catalog_price_versions' OR TG_OP <> 'UPDATE'
              OR old_row->>'lifecycle_status' <> 'draft' OR new_row->>'lifecycle_status' <> 'submitted'
              OR NOT changed_keys <@ allowed_keys THEN
              RAISE EXCEPTION 'Invalid Price submit boundary' USING ERRCODE = '42501';
            END IF;
            target_type := 'catalog.price_version';
          WHEN 'price_cancel' THEN
            allowed_keys := ARRAY['lifecycle_status', 'cancelled_at', 'lock_version', 'updated_at'];
            IF TG_TABLE_NAME <> 'catalog_price_versions' OR TG_OP <> 'UPDATE'
              OR old_row->>'lifecycle_status' NOT IN ('draft', 'submitted')
              OR new_row->>'lifecycle_status' <> 'cancelled' OR NOT changed_keys <@ allowed_keys THEN
              RAISE EXCEPTION 'Invalid Price cancel boundary' USING ERRCODE = '42501';
            END IF;
            target_type := 'catalog.price_version';
          WHEN 'assortment_upsert' THEN
            IF TG_TABLE_NAME = 'catalog_branch_menus' THEN
              allowed_keys := ARRAY['publication_status', 'published_at', 'lock_version', 'updated_at'];
              IF TG_OP = 'UPDATE' AND NOT changed_keys <@ allowed_keys THEN
                RAISE EXCEPTION 'Invalid Branch Menu draft boundary' USING ERRCODE = '42501';
              END IF;
              IF new_row->>'publication_status' <> 'draft' THEN
                RAISE EXCEPTION 'Assortment may only draft its Branch Menu' USING ERRCODE = '42501';
              END IF;
              primary_mutation := false;
            ELSE
              allowed_keys := ARRAY['included', 'available', 'position', 'lock_version', 'updated_at'];
              IF TG_TABLE_NAME <> 'catalog_branch_assortments'
                OR (TG_OP = 'UPDATE' AND NOT changed_keys <@ allowed_keys) THEN
                RAISE EXCEPTION 'Invalid Branch Assortment boundary' USING ERRCODE = '42501';
              END IF;
              target_type := 'catalog.branch_assortment';
            END IF;
          WHEN 'menu_publish' THEN
            allowed_keys := ARRAY['publication_status', 'published_at', 'publication_revision', 'lock_version', 'updated_at'];
            IF TG_TABLE_NAME <> 'catalog_branch_menus'
              OR (TG_OP = 'UPDATE' AND NOT changed_keys <@ allowed_keys)
              OR new_row->>'publication_status' <> 'published' THEN
              RAISE EXCEPTION 'Invalid Branch Menu publish boundary' USING ERRCODE = '42501';
            END IF;
            target_type := 'catalog.branch_menu';
          ELSE
            RAISE EXCEPTION 'Catalog runtime operation is not approved' USING ERRCODE = '42501';
        END CASE;

        IF primary_mutation THEN
          INSERT INTO public.catalog_runtime_pending_audits (
            id, context_id, operation, target_type, target_id, audited
          ) VALUES (
            pg_catalog.gen_random_uuid(), context_record.id, context_record.operation,
            target_type, (new_row->>'id')::uuid, false
          );
        END IF;
        RETURN NEW;
      EXCEPTION
        WHEN no_data_found OR too_many_rows THEN
          RAISE EXCEPTION 'Catalog runtime mutation lacks one exact authorization context'
            USING ERRCODE = '42501';
      END;
      $function$;

      CREATE FUNCTION public.catalog_complete_runtime_mutation(p_context_id uuid, p_event_id uuid)
      RETURNS void
      LANGUAGE plpgsql VOLATILE SECURITY DEFINER
      SET search_path = pg_catalog, pg_temp
      AS $function$
      DECLARE
        context_record public.catalog_runtime_mutation_contexts%ROWTYPE;
        pending_record public.catalog_runtime_pending_audits%ROWTYPE;
      BEGIN
        SELECT * INTO STRICT context_record
        FROM public.catalog_runtime_mutation_contexts
        WHERE id = p_context_id
          AND backend_pid = pg_backend_pid()
          AND transaction_id = txid_current();

        SELECT * INTO pending_record
        FROM public.catalog_runtime_pending_audits
        WHERE context_id = p_context_id;
        IF NOT FOUND THEN
          DELETE FROM public.catalog_runtime_mutation_contexts WHERE id = p_context_id;
          RETURN;
        END IF;

        IF NOT EXISTS (
          SELECT 1
          FROM public.organization_audit_events AS events
          WHERE events.id = p_event_id
            AND events.organization_id = context_record.organization_id
            AND events.actor_user_id = context_record.actor_id
            AND events.actor_session_id = context_record.session_id
            AND events.correlation_id = context_record.correlation_id
            AND events.target_type = pending_record.target_type
            AND events.target_id = pending_record.target_id
            AND events.metadata->>'operation' = pending_record.operation
            AND events.metadata->>'capability' = context_record.capability
            AND events.metadata->>'assurance_reference' = context_record.assurance_reference::text
            AND events.metadata->>'role_assignment_reference' = context_record.role_assignment_reference::text
        ) THEN
          RAISE EXCEPTION 'Matching Catalog audit evidence is required'
            USING ERRCODE = '42501';
        END IF;

        UPDATE public.catalog_runtime_pending_audits
        SET audited = true, event_id = p_event_id
        WHERE id = pending_record.id;
      END;
      $function$;

      CREATE FUNCTION public.catalog_require_runtime_audit()
      RETURNS trigger
      LANGUAGE plpgsql VOLATILE SECURITY DEFINER
      SET search_path = pg_catalog, pg_temp
      AS $function$
      DECLARE
        current_record public.catalog_runtime_pending_audits%ROWTYPE;
      BEGIN
        SELECT * INTO current_record
        FROM public.catalog_runtime_pending_audits
        WHERE id = NEW.id;
        IF NOT FOUND THEN
          RETURN NULL;
        END IF;
        IF NOT current_record.audited OR current_record.event_id IS NULL THEN
          RAISE EXCEPTION 'Catalog runtime mutation must commit with matching audit evidence'
            USING ERRCODE = '42501';
        END IF;
        DELETE FROM public.catalog_runtime_pending_audits WHERE id = current_record.id;
        DELETE FROM public.catalog_runtime_mutation_contexts WHERE id = current_record.context_id;
        RETURN NULL;
      END;
      $function$;
    SQL
  end

  def create_runtime_guard_triggers!
    GUARDED_TABLES.each do |table|
      execute <<~SQL
        CREATE TRIGGER catalog_runtime_mutation_guard
        BEFORE INSERT OR UPDATE ON public.#{table}
        FOR EACH ROW EXECUTE FUNCTION public.catalog_guard_runtime_mutation();
      SQL
    end
    execute <<~SQL
      CREATE CONSTRAINT TRIGGER catalog_runtime_audit_required
      AFTER INSERT ON public.catalog_runtime_pending_audits
      DEFERRABLE INITIALLY DEFERRED
      FOR EACH ROW EXECUTE FUNCTION public.catalog_require_runtime_audit();
    SQL
  end
end
