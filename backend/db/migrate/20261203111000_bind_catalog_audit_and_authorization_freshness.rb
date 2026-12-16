require_relative "../../app/contexts/platform/audit_evidence/infrastructure/catalog_integrity_registrations"

class BindCatalogAuditAndAuthorizationFreshness < ActiveRecord::Migration[8.1]
  GUARDED_TABLES = %w[
    categories products product_variants catalog_modifier_groups catalog_modifier_options
    catalog_modifier_applications catalog_price_versions catalog_branch_assortments catalog_branch_menus
  ].freeze

  def up
    execute Platform::AuditEvidence::Infrastructure::CatalogIntegrityRegistrations.catalog_insert_sql(
      catalog_table: "public.organization_audit_event_catalog"
    )
    prepare_evidence_tables!
    create_authorization_functions!
    create_audit_registration_function!
    create_audit_receipt_function!
    create_audit_replay_lookup_function!
    create_evidence_functions!
    create_completion_functions!
    install_triggers!
    execute <<~SQL
      DROP FUNCTION public.audit_evidence_catalog_receipt_matches(
        uuid, uuid, uuid, uuid, uuid, varchar, uuid, varchar, varchar, uuid, uuid
      );
    SQL
  end

  def down
    raise ActiveRecord::IrreversibleMigration,
      "trusted Catalog mutation attempts and exact Audit Evidence binding must not be removed in place"
  end

  private

  def prepare_evidence_tables!
    execute <<~SQL
      DELETE FROM public.catalog_runtime_pending_audits;
      DELETE FROM public.catalog_runtime_mutation_contexts;
    SQL
    add_column :catalog_runtime_mutation_contexts, :authorization_locked, :boolean,
      null: false, default: false
    add_column :catalog_runtime_mutation_contexts, :authorization_checked_at, :datetime

    add_column :catalog_runtime_pending_audits, :transaction_id, :bigint
    add_column :catalog_runtime_pending_audits, :registration_id, :uuid
    add_column :catalog_runtime_pending_audits, :producer_key, :string, limit: 100
    add_column :catalog_runtime_pending_audits, :event_type, :string, limit: 160
    add_column :catalog_runtime_pending_audits, :event_version, :integer, limit: 2
    add_column :catalog_runtime_pending_audits, :outcome, :string, limit: 24
    add_column :catalog_runtime_pending_audits, :stable_attempt_key, :string, limit: 255
    add_column :catalog_runtime_pending_audits, :before_state, :jsonb
    add_column :catalog_runtime_pending_audits, :before_state_digest, :string, limit: 64
    add_column :catalog_runtime_pending_audits, :after_state, :jsonb
    add_column :catalog_runtime_pending_audits, :after_state_digest, :string, limit: 64
    add_index :catalog_runtime_pending_audits, :event_id,
      unique: true, where: "event_id IS NOT NULL",
      name: "uq_catalog_runtime_pending_audit_event"
  end

  def create_authorization_functions!
    execute <<~SQL
      CREATE FUNCTION public.catalog_runtime_authorization_is_current(p_context_id uuid)
      RETURNS boolean
      LANGUAGE sql STABLE SECURITY DEFINER
      SET search_path = pg_catalog, pg_temp
      AS $function$
        SELECT EXISTS (
          SELECT 1
          FROM public.catalog_runtime_mutation_contexts AS contexts
          JOIN public.authentication_sessions AS sessions
            ON sessions.id = contexts.session_id AND sessions.user_id = contexts.actor_id
          JOIN public.users AS users
            ON users.id = contexts.actor_id AND users.organization_id = contexts.organization_id
          JOIN public.role_assignments AS roles
            ON roles.id = contexts.role_assignment_reference
           AND roles.user_id = contexts.actor_id
           AND roles.organization_id = contexts.organization_id
          JOIN public.session_mfa_assurances AS assurances
            ON assurances.id = contexts.assurance_reference
           AND assurances.session_id = contexts.session_id
           AND assurances.user_id = contexts.actor_id
           AND assurances.organization_id = contexts.organization_id
          WHERE contexts.id = p_context_id
            AND contexts.backend_pid = pg_backend_pid()
            AND contexts.transaction_id = txid_current()
            AND contexts.authorization_locked
            AND sessions.revoked_at IS NULL
            AND statement_timestamp() < sessions.idle_expires_at
            AND statement_timestamp() < sessions.absolute_expires_at
            AND users.status = 'active'
            AND roles.role_code = 'owner'
            AND roles.brand_id IS NULL
            AND roles.branch_id IS NULL
            AND roles.effective_from <= statement_timestamp()
            AND (roles.effective_until IS NULL OR roles.effective_until > statement_timestamp())
            AND roles.terminated_at IS NULL
            AND assurances.branch_id IS NULL
            AND assurances.action_code = contexts.capability
            AND assurances.verified_at <= statement_timestamp()
            AND assurances.expires_at > statement_timestamp()
            AND assurances.invalidated_at IS NULL
        );
      $function$;

      CREATE FUNCTION public.catalog_lock_runtime_authorization(p_context_id uuid)
      RETURNS void
      LANGUAGE plpgsql VOLATILE SECURITY DEFINER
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
        JOIN public.users AS users ON users.id = sessions.user_id
        WHERE sessions.id = context_record.session_id
          AND sessions.user_id = context_record.actor_id
          AND sessions.revoked_at IS NULL
          AND statement_timestamp() < sessions.idle_expires_at
          AND statement_timestamp() < sessions.absolute_expires_at
          AND users.organization_id = context_record.organization_id
          AND users.status = 'active'
        FOR SHARE OF sessions, users;
        IF NOT FOUND THEN
          RAISE EXCEPTION 'Live locked Session authority is required' USING ERRCODE = '42501';
        END IF;

        PERFORM 1
        FROM public.role_assignments AS roles
        WHERE roles.id = context_record.role_assignment_reference
          AND roles.user_id = context_record.actor_id
          AND roles.organization_id = context_record.organization_id
          AND roles.role_code = 'owner'
          AND roles.brand_id IS NULL
          AND roles.branch_id IS NULL
          AND roles.effective_from <= statement_timestamp()
          AND (roles.effective_until IS NULL OR roles.effective_until > statement_timestamp())
          AND roles.terminated_at IS NULL
        FOR SHARE;
        IF NOT FOUND THEN
          RAISE EXCEPTION 'Live locked Owner authority is required' USING ERRCODE = '42501';
        END IF;

        PERFORM 1
        FROM public.session_mfa_assurances AS assurances
        WHERE assurances.id = context_record.assurance_reference
          AND assurances.session_id = context_record.session_id
          AND assurances.user_id = context_record.actor_id
          AND assurances.organization_id = context_record.organization_id
          AND assurances.branch_id IS NULL
          AND assurances.action_code = context_record.capability
          AND assurances.verified_at <= statement_timestamp()
          AND assurances.expires_at > statement_timestamp()
          AND assurances.invalidated_at IS NULL
        FOR SHARE;
        IF NOT FOUND THEN
          RAISE EXCEPTION 'Live locked MFA authority is required' USING ERRCODE = '42501';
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

      CREATE FUNCTION public.catalog_require_fresh_runtime_authorization()
      RETURNS trigger
      LANGUAGE plpgsql VOLATILE SECURITY DEFINER
      SET search_path = pg_catalog, pg_temp
      AS $function$
      DECLARE
        table_owner varchar;
        context_id uuid;
      BEGIN
        SELECT roles.rolname INTO table_owner
        FROM pg_class AS tables
        JOIN pg_roles AS roles ON roles.oid = tables.relowner
        WHERE tables.oid = TG_RELID;
        IF session_user = table_owner OR pg_has_role(session_user, table_owner, 'MEMBER') THEN
          RETURN NEW;
        END IF;

        SELECT id INTO STRICT context_id
        FROM public.catalog_runtime_mutation_contexts
        WHERE backend_pid = pg_backend_pid() AND transaction_id = txid_current();
        IF NOT public.catalog_runtime_authorization_is_current(context_id) THEN
          RAISE EXCEPTION 'Catalog runtime authorization is stale' USING ERRCODE = '42501';
        END IF;
        RETURN NEW;
      EXCEPTION
        WHEN no_data_found OR too_many_rows THEN
          RAISE EXCEPTION 'One exact fresh Catalog authorization context is required'
            USING ERRCODE = '42501';
      END;
      $function$;
    SQL
  end

  def create_audit_receipt_function!
    execute <<~SQL
      CREATE FUNCTION public.audit_evidence_catalog_receipt_matches(
        p_event_id uuid,
        p_organization_id uuid,
        p_actor_id uuid,
        p_session_id uuid,
        p_correlation_id uuid,
        p_target_type varchar,
        p_target_id uuid,
        p_operation varchar,
        p_capability varchar,
        p_assurance_reference uuid,
        p_role_assignment_reference uuid,
        p_registration_id uuid,
        p_producer_key varchar,
        p_event_type varchar,
        p_event_version smallint,
        p_stable_attempt_key varchar,
        p_outcome varchar,
        p_mutation_attempt_id uuid,
        p_before_state_digest varchar,
        p_after_state_digest varchar,
        p_before_state varchar,
        p_after_state varchar,
        p_transaction_id bigint
      ) RETURNS boolean
      LANGUAGE sql STABLE SECURITY DEFINER
      SET search_path = pg_catalog, pg_temp
      AS $function$
        SELECT EXISTS (
          SELECT 1
          FROM public.organization_audit_events AS events
          WHERE events.id = p_event_id
            AND events.id = p_mutation_attempt_id
            AND events.organization_id = p_organization_id
            AND events.actor_user_id = p_actor_id
            AND events.actor_session_id = p_session_id
            AND events.correlation_id = p_correlation_id
            AND events.target_type = p_target_type
            AND events.target_id = p_target_id
            AND events.registration_id = p_registration_id
            AND events.producer_key = p_producer_key
            AND events.event_type = p_event_type
            AND events.event_version = p_event_version
            AND events.idempotency_key = p_stable_attempt_key
            AND events.outcome = p_outcome
            AND events.metadata->>'operation' = p_operation
            AND events.metadata->>'capability' = p_capability
            AND events.metadata->>'assurance_reference' = p_assurance_reference::text
            AND events.metadata->>'role_assignment_reference' = p_role_assignment_reference::text
            AND events.metadata->>'mutation_attempt_id' = p_mutation_attempt_id::text
            AND events.metadata->>'before_state' = p_before_state
            AND events.metadata->>'before_state_digest' = p_before_state_digest
            AND events.metadata->>'after_state' = p_after_state
            AND events.metadata->>'after_state_digest' = p_after_state_digest
            AND encode(sha256(convert_to(events.metadata->>'before_state', 'UTF8')), 'hex') =
              p_before_state_digest
            AND encode(sha256(convert_to(events.metadata->>'after_state', 'UTF8')), 'hex') =
              p_after_state_digest
            AND events.xmin::text::bigint = mod(p_transaction_id, 4294967296)
        );
      $function$;

      REVOKE ALL ON FUNCTION public.audit_evidence_catalog_receipt_matches(
        uuid, uuid, uuid, uuid, uuid, varchar, uuid, varchar, varchar, uuid, uuid,
        uuid, varchar, varchar, smallint, varchar, varchar, uuid, varchar, varchar,
        varchar, varchar, bigint
      ) FROM PUBLIC;
    SQL
  end

  def create_audit_registration_function!
    execute <<~SQL
      CREATE OR REPLACE FUNCTION public.audit_evidence_catalog_registration(p_target_type varchar)
      RETURNS TABLE(
        registration_id uuid,
        producer_key varchar,
        event_type varchar,
        event_version smallint
      )
      LANGUAGE sql STABLE SECURITY DEFINER
      SET search_path = pg_catalog, pg_temp
      AS $function$
        SELECT
          registrations.registration_id,
          registrations.producer_key,
          registrations.event_type,
          registrations.event_version
        FROM public.organization_audit_event_catalog AS registrations
        WHERE registrations.producer_key = 'catalog.commercial_administration'
          AND registrations.target_type = p_target_type
          AND registrations.event_version = 2
          AND 'succeeded' = ANY(registrations.allowed_outcomes);
      $function$;

      REVOKE ALL ON FUNCTION public.audit_evidence_catalog_registration(varchar) FROM PUBLIC;
    SQL
  end

  def create_audit_replay_lookup_function!
    execute <<~SQL
      CREATE FUNCTION public.audit_evidence_find_catalog_append_receipt(
        p_organization_id uuid,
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
        uuid, varchar, uuid, varchar, varchar
      ) FROM PUBLIC;
    SQL
  end

  def create_evidence_functions!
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
        old_state jsonb;
        new_state jsonb;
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
        SELECT * INTO pending_record
        FROM public.catalog_runtime_pending_audits
        WHERE context_id = context_record.id;
        IF NOT FOUND THEN
          RETURN NEW;
        END IF;

        old_state := CASE WHEN TG_OP = 'INSERT' THEN 'null'::jsonb ELSE
          to_jsonb(OLD) - ARRAY['created_at', 'updated_at', 'creation_request_fingerprint', 'creation_result']::text[]
        END;
        new_state := to_jsonb(NEW) -
          ARRAY['created_at', 'updated_at', 'creation_request_fingerprint', 'creation_result']::text[];
        stable_key := CASE context_record.operation
          WHEN 'price_create' THEN
            'catalog.price.create/' || (to_jsonb(NEW)->>'id') || '/' ||
              (to_jsonb(NEW)->>'creation_request_id')
          ELSE
            'catalog.' || context_record.operation || '/' || (to_jsonb(NEW)->>'id') || '/' ||
              COALESCE(to_jsonb(NEW)->>'lock_version', '0')
        END;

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
            before_state = old_state,
            before_state_digest = encode(sha256(convert_to(old_state::text, 'UTF8')), 'hex'),
            after_state = new_state,
            after_state_digest = encode(sha256(convert_to(new_state::text, 'UTF8')), 'hex')
        WHERE id = pending_record.id
          AND transaction_id IS NULL;
        IF NOT FOUND THEN
          RAISE EXCEPTION 'Catalog mutation evidence was already captured' USING ERRCODE = '42501';
        END IF;
        RETURN NEW;
      EXCEPTION
        WHEN no_data_found OR too_many_rows THEN
          RAISE EXCEPTION 'Exact Catalog mutation evidence cannot be established'
            USING ERRCODE = '42501';
      END;
      $function$;

      CREATE OR REPLACE FUNCTION public.catalog_runtime_mutation_evidence(p_context_id uuid)
      RETURNS TABLE(
        attempt_id uuid,
        operation varchar,
        target_type varchar,
        target_id uuid,
        stable_attempt_key varchar,
        before_state varchar,
        before_state_digest varchar,
        after_state varchar,
        after_state_digest varchar
      )
      LANGUAGE plpgsql STABLE SECURITY DEFINER
      SET search_path = pg_catalog, pg_temp
      AS $function$
      BEGIN
        IF NOT public.catalog_runtime_authorization_is_current(p_context_id) THEN
          RAISE EXCEPTION 'Catalog runtime authorization is stale' USING ERRCODE = '42501';
        END IF;
        RETURN QUERY
        SELECT
          contexts.id,
          pending.operation,
          pending.target_type,
          pending.target_id,
          pending.stable_attempt_key,
          pending.before_state::text::varchar,
          pending.before_state_digest,
          pending.after_state::text::varchar,
          pending.after_state_digest
        FROM public.catalog_runtime_mutation_contexts AS contexts
        JOIN public.catalog_runtime_pending_audits AS pending ON pending.context_id = contexts.id
        WHERE contexts.id = p_context_id
          AND contexts.backend_pid = pg_backend_pid()
          AND contexts.transaction_id = txid_current()
          AND pending.transaction_id = contexts.transaction_id
          AND pending.registration_id IS NOT NULL
          AND pending.stable_attempt_key IS NOT NULL
          AND pending.before_state_digest IS NOT NULL
          AND pending.after_state_digest IS NOT NULL;
        IF NOT FOUND THEN
          RAISE EXCEPTION 'Database-derived Catalog mutation evidence is required'
            USING ERRCODE = '42501';
        END IF;
      END;
      $function$;
    SQL
  end

  def create_completion_functions!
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
          DELETE FROM public.catalog_runtime_mutation_contexts WHERE id = p_context_id;
          RETURN;
        END IF;
        IF pending_record.audited OR pending_record.event_id IS NOT NULL THEN
          RAISE EXCEPTION 'Catalog mutation evidence was already completed' USING ERRCODE = '42501';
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

      CREATE OR REPLACE FUNCTION public.catalog_require_runtime_audit()
      RETURNS trigger
      LANGUAGE plpgsql VOLATILE SECURITY DEFINER
      SET search_path = pg_catalog, pg_temp
      AS $function$
      DECLARE
        context_record public.catalog_runtime_mutation_contexts%ROWTYPE;
        current_record public.catalog_runtime_pending_audits%ROWTYPE;
      BEGIN
        SELECT * INTO current_record
        FROM public.catalog_runtime_pending_audits
        WHERE id = NEW.id;
        IF NOT FOUND THEN
          RETURN NULL;
        END IF;
        SELECT * INTO STRICT context_record
        FROM public.catalog_runtime_mutation_contexts
        WHERE id = current_record.context_id
          AND backend_pid = pg_backend_pid()
          AND transaction_id = txid_current();
        IF NOT public.catalog_runtime_authorization_is_current(context_record.id) THEN
          RAISE EXCEPTION 'Catalog authorization must remain current through commit'
            USING ERRCODE = '42501';
        END IF;
        IF NOT current_record.audited OR current_record.event_id IS NULL
          OR NOT public.audit_evidence_catalog_receipt_matches(
            current_record.event_id,
            context_record.organization_id,
            context_record.actor_id,
            context_record.session_id,
            context_record.correlation_id,
            current_record.target_type,
            current_record.target_id,
            current_record.operation,
            context_record.capability,
            context_record.assurance_reference,
            context_record.role_assignment_reference,
            current_record.registration_id,
            current_record.producer_key,
            current_record.event_type,
            current_record.event_version,
            current_record.stable_attempt_key,
            current_record.outcome,
            context_record.id,
            current_record.before_state_digest,
            current_record.after_state_digest,
            current_record.before_state::text,
            current_record.after_state::text,
            current_record.transaction_id
          ) THEN
          RAISE EXCEPTION 'Catalog mutation must commit with exact current-transaction audit evidence'
            USING ERRCODE = '42501';
        END IF;
        DELETE FROM public.catalog_runtime_pending_audits WHERE id = current_record.id;
        DELETE FROM public.catalog_runtime_mutation_contexts WHERE id = current_record.context_id;
        RETURN NULL;
      END;
      $function$;
    SQL
  end

  def install_triggers!
    GUARDED_TABLES.each do |table|
      execute <<~SQL
        CREATE TRIGGER catalog_runtime_authorization_freshness
        BEFORE INSERT OR UPDATE ON public.#{table}
        FOR EACH ROW EXECUTE FUNCTION public.catalog_require_fresh_runtime_authorization();

        CREATE TRIGGER catalog_runtime_mutation_evidence
        AFTER INSERT OR UPDATE ON public.#{table}
        FOR EACH ROW EXECUTE FUNCTION public.catalog_capture_runtime_mutation_evidence();
      SQL
    end
    execute <<~SQL
      DROP TRIGGER catalog_runtime_audit_required ON public.catalog_runtime_pending_audits;
      CREATE CONSTRAINT TRIGGER catalog_runtime_audit_required
      AFTER INSERT ON public.catalog_runtime_pending_audits
      DEFERRABLE INITIALLY DEFERRED
      FOR EACH ROW EXECUTE FUNCTION public.catalog_require_runtime_audit();
    SQL
  end
end
