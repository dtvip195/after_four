class EnforceCatalogPermissionProfileAuthority < ActiveRecord::Migration[8.1]
  def up
    repair_price_creation_integrity
    repair_price_history_protection
    add_catalog_authorization_timestamp
    replace_catalog_runtime_open
    replace_catalog_runtime_lock
    replace_catalog_runtime_freshness
  end

  def down
    raise ActiveRecord::IrreversibleMigration,
      "Catalog runtime authority no longer supports role or Owner authorization"
  end

  private

  def repair_price_creation_integrity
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
          'lifecycle_status', 'lock_version', 'publication_decision_reference',
          'published_at', 'submitted_at', 'variant_id'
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

  def repair_price_history_protection
    execute <<~SQL
      CREATE OR REPLACE FUNCTION public.catalog_protect_price_version_history()
      RETURNS trigger
      LANGUAGE plpgsql VOLATILE
      SET search_path = pg_catalog, public
      AS $function$
      BEGIN
        IF NEW.brand_id IS DISTINCT FROM OLD.brand_id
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
        ELSIF OLD.lifecycle_status = 'submitted' AND
            NEW.lifecycle_status NOT IN ('submitted', 'draft', 'published', 'cancelled') THEN
          RAISE EXCEPTION 'Submitted Price transition is invalid'
            USING ERRCODE = '23514', CONSTRAINT = 'catalog_price_versions_transition_allowed';
        END IF;
        RETURN NEW;
      END;
      $function$;
    SQL
  end

  def add_catalog_authorization_timestamp
    add_column :catalog_runtime_mutation_contexts, :authorized_at, :timestamptz
    execute <<~SQL
      UPDATE public.catalog_runtime_mutation_contexts
      SET authorized_at = opened_at
      WHERE authorized_at IS NULL
    SQL
    change_column_null :catalog_runtime_mutation_contexts, :authorized_at, false
  end

  def replace_catalog_runtime_open
    execute <<~SQL
      DROP FUNCTION public.catalog_open_runtime_mutation(
        varchar, varchar, uuid, uuid, uuid, uuid, uuid, uuid, uuid, uuid, varchar
      );

      CREATE FUNCTION public.catalog_open_runtime_mutation(
        p_operation varchar,
        p_session_secret varchar,
        p_brand_id uuid,
        p_branch_id uuid,
        p_actor_id uuid,
        p_session_id uuid,
        p_correlation_id uuid,
        p_assurance_reference uuid,
        p_role_assignment_reference uuid,
        p_target_id uuid,
        p_replay_key varchar,
        p_authorized_at timestamptz
      ) RETURNS uuid
      LANGUAGE plpgsql SECURITY DEFINER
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
          WHEN 'price_publish' THEN 'catalog.price.publish'
          WHEN 'price_cancel' THEN 'catalog.price.manage'
          WHEN 'assortment_upsert' THEN 'catalog.branch_assortment.manage'
          WHEN 'availability_transition' THEN 'pos.catalog.availability.manage'
          WHEN 'menu_publish' THEN 'catalog.branch_menu.publish'
          ELSE NULL
        END;
        IF required_capability IS NULL THEN
          RAISE EXCEPTION 'Catalog runtime operation is not approved' USING ERRCODE = '42501';
        END IF;
        IF p_branch_id IS NULL OR p_assurance_reference IS DISTINCT FROM p_role_assignment_reference THEN
          RAISE EXCEPTION 'One selected Branch membership is required for Catalog mutation'
            USING ERRCODE = '42501';
        END IF;
        IF (p_operation = 'price_create') IS DISTINCT FROM (p_replay_key IS NOT NULL)
          OR (p_operation = 'price_create' AND (
            p_target_id IS NOT NULL
            OR length(p_replay_key) NOT BETWEEN 16 AND 200
            OR p_replay_key COLLATE "C" !~ '^[!-~]+$'
          )) THEN
          RAISE EXCEPTION 'Price creation requires one exact replay key' USING ERRCODE = '42501';
        END IF;

        IF p_operation = 'price_cancel' THEN
          SELECT lifecycle_status INTO current_price_status
          FROM public.catalog_price_versions
          WHERE id = p_target_id AND brand_id = p_brand_id AND branch_id = p_branch_id;
          IF current_price_status = 'published' THEN
            RAISE EXCEPTION 'Published Price cancellation authority remains unresolved'
              USING ERRCODE = '42501';
          END IF;
        END IF;

        IF NOT public.access_control_permission_profile_authority_is_current(
          p_session_secret,
          p_actor_id,
          p_brand_id,
          p_branch_id,
          p_session_id,
          required_capability,
          p_role_assignment_reference,
          p_authorized_at
        ) THEN
          RAISE EXCEPTION 'Current Permission Profile authority is required for Catalog mutation'
            USING ERRCODE = '42501';
        END IF;

        INSERT INTO public.catalog_runtime_mutation_contexts (
          id, backend_pid, transaction_id, operation, capability,
          brand_id, branch_id, actor_id, session_id,
          correlation_id, assurance_reference, role_assignment_reference,
          target_id, replay_key, opened_at, authorized_at
        ) VALUES (
          context_id, pg_backend_pid(), txid_current(), p_operation, required_capability,
          p_brand_id, p_branch_id, p_actor_id, p_session_id,
          p_correlation_id, p_assurance_reference, p_role_assignment_reference,
          p_target_id, p_replay_key, statement_timestamp(), p_authorized_at
        );
        RETURN context_id;
      END;
      $function$;

      REVOKE ALL ON FUNCTION public.catalog_open_runtime_mutation(
        varchar, varchar, uuid, uuid, uuid, uuid, uuid, uuid, uuid, uuid, varchar, timestamptz
      ) FROM PUBLIC;
    SQL
  end

  def replace_catalog_runtime_lock
    execute <<~SQL
      CREATE OR REPLACE FUNCTION public.catalog_lock_runtime_authorization(p_context_id uuid)
      RETURNS void
      LANGUAGE plpgsql SECURITY DEFINER
      SET search_path = pg_catalog, pg_temp
      AS $function$
      DECLARE
        context_record public.catalog_runtime_mutation_contexts%ROWTYPE;
      BEGIN
        SELECT * INTO STRICT context_record
        FROM public.catalog_runtime_mutation_contexts
        WHERE id = p_context_id
          AND backend_pid = pg_backend_pid()
          AND transaction_id = txid_current()
          AND NOT authorization_locked;

        PERFORM 1
        FROM public.authentication_sessions AS sessions
        JOIN public.users AS users
          ON users.id = sessions.user_id
         AND users.brand_id = sessions.brand_id
         AND users.security_version = sessions.security_version
        JOIN public.workforce_branch_memberships AS memberships
          ON memberships.id = sessions.workforce_branch_membership_id
         AND memberships.user_id = users.id
         AND memberships.brand_id = users.brand_id
        JOIN public.branches AS branches
          ON branches.id = memberships.branch_id
         AND branches.brand_id = memberships.brand_id
        JOIN public.permission_profile_revisions AS revisions
          ON revisions.id = memberships.permission_profile_revision_id
         AND revisions.brand_id = memberships.brand_id
        JOIN public.permission_profiles AS profiles
          ON profiles.id = revisions.permission_profile_id
         AND profiles.brand_id = revisions.brand_id
        JOIN public.permission_grants AS grants
          ON grants.permission_profile_revision_id = revisions.id
         AND grants.capability_code = context_record.capability
        WHERE sessions.id = context_record.session_id
          AND sessions.user_id = context_record.actor_id
          AND sessions.brand_id = context_record.brand_id
          AND sessions.workforce_branch_membership_id = context_record.role_assignment_reference
          AND sessions.revoked_at IS NULL
          AND statement_timestamp() < sessions.idle_expires_at
          AND statement_timestamp() < sessions.absolute_expires_at
          AND users.status = 'active'
          AND memberships.id = context_record.role_assignment_reference
          AND memberships.brand_id = context_record.brand_id
          AND memberships.branch_id = context_record.branch_id
          AND memberships.status = 'active'
          AND branches.platform_status = 'active'
          AND revisions.status IN ('published', 'superseded')
          AND profiles.status = 'active'
        FOR SHARE OF sessions, users, memberships, branches, revisions, profiles, grants;
        IF NOT FOUND THEN
          RAISE EXCEPTION 'Live locked Permission Profile authority is required'
            USING ERRCODE = '42501';
        END IF;

        UPDATE public.catalog_runtime_mutation_contexts
        SET authorization_locked = true,
            authorization_checked_at = statement_timestamp()
        WHERE id = context_record.id;
      EXCEPTION
        WHEN no_data_found OR too_many_rows THEN
          RAISE EXCEPTION 'One exact Catalog authorization context is required'
            USING ERRCODE = '42501';
      END;
      $function$;

      REVOKE ALL ON FUNCTION public.catalog_lock_runtime_authorization(uuid) FROM PUBLIC;
    SQL
  end

  def replace_catalog_runtime_freshness
    execute <<~SQL
      CREATE OR REPLACE FUNCTION public.catalog_runtime_authorization_is_current(p_context_id uuid)
      RETURNS boolean
      LANGUAGE sql STABLE SECURITY DEFINER
      SET search_path = pg_catalog, pg_temp
      AS $function$
        SELECT EXISTS (
          SELECT 1
          FROM public.catalog_runtime_mutation_contexts AS contexts
          JOIN public.authentication_sessions AS sessions
            ON sessions.id = contexts.session_id
           AND sessions.user_id = contexts.actor_id
           AND sessions.brand_id = contexts.brand_id
           AND sessions.workforce_branch_membership_id = contexts.role_assignment_reference
          JOIN public.users AS users
            ON users.id = sessions.user_id
           AND users.brand_id = sessions.brand_id
           AND users.security_version = sessions.security_version
          JOIN public.workforce_branch_memberships AS memberships
            ON memberships.id = sessions.workforce_branch_membership_id
           AND memberships.user_id = users.id
           AND memberships.brand_id = users.brand_id
          JOIN public.branches AS branches
            ON branches.id = memberships.branch_id
           AND branches.brand_id = memberships.brand_id
          JOIN public.permission_profile_revisions AS revisions
            ON revisions.id = memberships.permission_profile_revision_id
           AND revisions.brand_id = memberships.brand_id
          JOIN public.permission_profiles AS profiles
            ON profiles.id = revisions.permission_profile_id
           AND profiles.brand_id = revisions.brand_id
          JOIN public.permission_grants AS grants
            ON grants.permission_profile_revision_id = revisions.id
           AND grants.capability_code = contexts.capability
          WHERE contexts.id = p_context_id
            AND contexts.backend_pid = pg_backend_pid()
            AND contexts.transaction_id = txid_current()
            AND contexts.authorization_locked
            AND contexts.assurance_reference = contexts.role_assignment_reference
            AND sessions.revoked_at IS NULL
            AND statement_timestamp() < sessions.idle_expires_at
            AND statement_timestamp() < sessions.absolute_expires_at
            AND users.status = 'active'
            AND memberships.id = contexts.role_assignment_reference
            AND memberships.brand_id = contexts.brand_id
            AND memberships.branch_id = contexts.branch_id
            AND memberships.status = 'active'
            AND branches.platform_status = 'active'
            AND revisions.status IN ('published', 'superseded')
            AND profiles.status = 'active'
        );
      $function$;

      REVOKE ALL ON FUNCTION public.catalog_runtime_authorization_is_current(uuid) FROM PUBLIC;
    SQL
  end
end
