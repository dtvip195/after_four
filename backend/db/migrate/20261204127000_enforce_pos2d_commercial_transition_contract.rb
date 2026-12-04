class EnforcePos2dCommercialTransitionContract < ActiveRecord::Migration[8.1]
  def up
    lock_and_preflight!
    create_transition_tables!
    expand_acceptance_evidence!
    create_audit_receipt_contract!
    create_transition_boundary!
    install_transition_triggers!
  end

  def down
    raise ActiveRecord::IrreversibleMigration,
      "database-captured commercial transitions and their Audit bindings cannot be safely discarded"
  end

  private

  def lock_and_preflight!
    execute <<~SQL
      LOCK TABLE public.orders, public.order_items, public.order_operation_receipts,
        public.order_repricing_acceptances IN ACCESS EXCLUSIVE MODE;

      DO $block$
      BEGIN
        IF EXISTS (SELECT 1 FROM public.order_repricing_acceptances) THEN
          RAISE EXCEPTION
            'POS 2D transition-contract preflight cannot invent provenance for existing acceptance rows';
        END IF;
      END;
      $block$;
    SQL
  end

  def create_transition_tables!
    execute <<~SQL
      CREATE TABLE public.order_commercial_transition_contexts (
        id uuid PRIMARY KEY,
        backend_pid integer NOT NULL,
        transaction_id bigint NOT NULL,
        operation_type varchar(40) NOT NULL,
        capability varchar(120) NOT NULL,
        authority_kind varchar(32) NOT NULL,
        organization_id uuid NOT NULL,
        branch_id uuid NOT NULL,
        order_id uuid NOT NULL,
        order_item_id uuid,
        order_version_at_open integer,
        actor_id uuid NOT NULL,
        session_id uuid NOT NULL,
        correlation_id uuid NOT NULL,
        role_assignment_reference uuid NOT NULL,
        employee_reference uuid,
        assurance_reference uuid,
        idempotency_key varchar(200) NOT NULL,
        request_fingerprint varchar(64) NOT NULL,
        authorized_at timestamptz NOT NULL,
        opened_at timestamptz NOT NULL,
        authorization_locked boolean NOT NULL DEFAULT false,
        before_state jsonb,
        after_state jsonb,
        audit_event_id uuid,
        completed_at timestamptz,
        CONSTRAINT order_commercial_transition_contexts_operation_valid
          CHECK (operation_type IN (
            'draft_create', 'item_add', 'item_update', 'item_remove', 'draft_reprice', 'confirm'
          )),
        CONSTRAINT order_commercial_transition_contexts_capability_valid
          CHECK (capability = CASE operation_type
            WHEN 'draft_create' THEN 'pos.orders.create'
            WHEN 'confirm' THEN 'pos.orders.confirm'
            ELSE 'pos.orders.update'
          END),
        CONSTRAINT order_commercial_transition_contexts_authority_valid
          CHECK (authority_kind IN ('owner', 'branch_manager', 'staff')),
        CONSTRAINT order_commercial_transition_contexts_fingerprint_valid
          CHECK (request_fingerprint ~ '^[0-9a-f]{64}$'),
        CONSTRAINT order_commercial_transition_contexts_key_valid
          CHECK (length(idempotency_key) BETWEEN 16 AND 200 AND idempotency_key COLLATE "C" ~ '^[!-~]+$'),
        CONSTRAINT order_commercial_transition_contexts_open_version_valid
          CHECK ((operation_type = 'draft_create' AND order_version_at_open IS NULL)
            OR (operation_type <> 'draft_create' AND order_version_at_open >= 0)),
        CONSTRAINT order_commercial_transition_contexts_times_finite
          CHECK (isfinite(authorized_at) AND isfinite(opened_at)
            AND (completed_at IS NULL OR isfinite(completed_at))),
        CONSTRAINT order_commercial_transition_contexts_completion_pair
          CHECK ((audit_event_id IS NULL) = (completed_at IS NULL)),
        CONSTRAINT order_commercial_transition_contexts_states_valid
          CHECK ((before_state IS NULL OR jsonb_typeof(before_state) IN ('object', 'array', 'null'))
            AND (after_state IS NULL OR jsonb_typeof(after_state) IN ('object', 'array', 'null'))),
        CONSTRAINT fk_order_commercial_transition_contexts_order_branch
          FOREIGN KEY (order_id, branch_id) REFERENCES public.orders(id, branch_id)
          ON DELETE RESTRICT DEFERRABLE INITIALLY DEFERRED
      );
      CREATE UNIQUE INDEX uq_order_commercial_transition_transaction
        ON public.order_commercial_transition_contexts(backend_pid, transaction_id);

      ALTER TABLE public.order_operation_receipts
        DROP CONSTRAINT order_operation_receipts_type_valid,
        ADD CONSTRAINT order_operation_receipts_type_valid
          CHECK (operation_type IN (
            'draft_create', 'item_add', 'item_update', 'item_remove', 'draft_reprice', 'confirm'
          ));

      CREATE TABLE public.order_commercial_transition_attempts (
        id uuid PRIMARY KEY,
        context_id uuid NOT NULL,
        branch_id uuid NOT NULL,
        order_id uuid NOT NULL,
        order_item_id uuid NOT NULL,
        acceptance_sequence integer NOT NULL,
        item_created_at timestamptz NOT NULL,
        before_variant_id uuid NOT NULL,
        after_variant_id uuid NOT NULL,
        before_price_version_id uuid NOT NULL,
        after_price_version_id uuid NOT NULL,
        before_evidence_fingerprint varchar(64) NOT NULL,
        after_evidence_fingerprint varchar(64) NOT NULL,
        before_unit_price_amount bigint NOT NULL,
        after_unit_price_amount bigint NOT NULL,
        before_publication_decision_reference uuid NOT NULL,
        after_publication_decision_reference uuid NOT NULL,
        before_currency_code varchar(3) NOT NULL,
        after_currency_code varchar(3) NOT NULL,
        before_quantity integer NOT NULL,
        after_quantity integer NOT NULL,
        before_line_total_amount bigint NOT NULL,
        after_line_total_amount bigint NOT NULL,
        before_state jsonb NOT NULL,
        after_state jsonb NOT NULL,
        captured_at timestamptz NOT NULL,
        CONSTRAINT fk_order_commercial_transition_attempts_context
          FOREIGN KEY (context_id) REFERENCES public.order_commercial_transition_contexts(id)
          ON DELETE RESTRICT,
        CONSTRAINT fk_order_commercial_transition_attempts_order_branch
          FOREIGN KEY (order_id, branch_id) REFERENCES public.orders(id, branch_id) ON DELETE RESTRICT,
        CONSTRAINT order_commercial_transition_attempts_sequence_positive
          CHECK (acceptance_sequence > 0),
        CONSTRAINT order_commercial_transition_attempts_amounts_positive
          CHECK (before_unit_price_amount > 0 AND after_unit_price_amount > 0
            AND before_line_total_amount > 0 AND after_line_total_amount > 0),
        CONSTRAINT order_commercial_transition_attempts_quantities_valid
          CHECK (before_quantity BETWEEN 1 AND 99 AND after_quantity BETWEEN 1 AND 99),
        CONSTRAINT order_commercial_transition_attempts_fingerprints_valid
          CHECK (before_evidence_fingerprint ~ '^[0-9a-f]{64}$'
            AND after_evidence_fingerprint ~ '^[0-9a-f]{64}$'),
        CONSTRAINT order_commercial_transition_attempts_states_object
          CHECK (jsonb_typeof(before_state) = 'object' AND jsonb_typeof(after_state) = 'object'),
        CONSTRAINT order_commercial_transition_attempts_captured_at_finite
          CHECK (isfinite(captured_at))
      );
      CREATE UNIQUE INDEX uq_order_commercial_transition_context_item
        ON public.order_commercial_transition_attempts(context_id, order_item_id);
      CREATE UNIQUE INDEX uq_order_commercial_transition_item_sequence
        ON public.order_commercial_transition_attempts(order_item_id, acceptance_sequence);
    SQL
  end

  def expand_acceptance_evidence!
    execute <<~SQL
      DROP TRIGGER order_repricing_acceptances_validate_insert
        ON public.order_repricing_acceptances;
      DROP FUNCTION public.validate_order_repricing_acceptance_insert();

      ALTER TABLE public.order_repricing_acceptances
        DROP CONSTRAINT order_repricing_acceptances_operation_valid,
        DROP CONSTRAINT order_repricing_acceptances_fingerprints_valid,
        DROP CONSTRAINT order_repricing_acceptances_context_valid,
        ADD COLUMN transition_id uuid NOT NULL,
        ADD COLUMN organization_id uuid NOT NULL,
        ADD COLUMN before_quantity integer NOT NULL,
        ADD COLUMN after_quantity integer NOT NULL,
        ADD COLUMN operation_receipt_id uuid NOT NULL,
        ADD COLUMN session_id uuid NOT NULL,
        ADD COLUMN capability varchar(120) NOT NULL,
        ADD COLUMN authority_kind varchar(32) NOT NULL,
        ADD COLUMN role_assignment_reference uuid NOT NULL,
        ADD COLUMN employee_reference uuid,
        ADD COLUMN assurance_reference uuid,
        ADD COLUMN request_fingerprint varchar(64) NOT NULL,
        ADD COLUMN before_state_digest varchar(64) NOT NULL,
        ADD COLUMN after_state_digest varchar(64) NOT NULL,
        ADD COLUMN audit_event_id uuid NOT NULL,
        ADD COLUMN producer_key varchar(100) NOT NULL,
        ADD COLUMN event_type varchar(160) NOT NULL,
        ADD COLUMN event_version smallint NOT NULL;

      ALTER TABLE public.order_repricing_acceptances
        ADD CONSTRAINT order_repricing_acceptances_operation_valid
          CHECK (operation_type IN ('item_update', 'draft_reprice')),
        ADD CONSTRAINT order_repricing_acceptances_transition_valid
          CHECK (
            before_price_version_id IS DISTINCT FROM after_price_version_id
            OR before_evidence_fingerprint IS DISTINCT FROM after_evidence_fingerprint
            OR before_unit_price_amount IS DISTINCT FROM after_unit_price_amount
            OR before_publication_decision_reference IS DISTINCT FROM after_publication_decision_reference
            OR before_quantity IS DISTINCT FROM after_quantity
          ),
        ADD CONSTRAINT order_repricing_acceptances_fingerprints_valid
          CHECK (before_evidence_fingerprint ~ '^[0-9a-f]{64}$'
            AND after_evidence_fingerprint ~ '^[0-9a-f]{64}$'),
        ADD CONSTRAINT order_repricing_acceptances_context_valid
          CHECK (currency_code = 'VND' AND before_quantity BETWEEN 1 AND 99
            AND after_quantity BETWEEN 1 AND 99 AND quantity = after_quantity),
        ADD CONSTRAINT order_repricing_acceptances_authority_valid
          CHECK (capability = 'pos.orders.update'
            AND authority_kind IN ('owner', 'branch_manager', 'staff')),
        ADD CONSTRAINT order_repricing_acceptances_digests_valid
          CHECK (before_state_digest ~ '^[0-9a-f]{64}$'
            AND after_state_digest ~ '^[0-9a-f]{64}$'),
        ADD CONSTRAINT order_repricing_acceptances_producer_valid
          CHECK (producer_key = 'orders.pos_operations' AND event_version = 1),
        ADD CONSTRAINT fk_order_repricing_acceptances_receipt_id
          FOREIGN KEY (operation_receipt_id) REFERENCES public.order_operation_receipts(id)
          ON DELETE RESTRICT;

      CREATE UNIQUE INDEX uq_order_repricing_acceptances_transition
        ON public.order_repricing_acceptances(transition_id);
      CREATE UNIQUE INDEX uq_order_repricing_acceptances_audit_transition
        ON public.order_repricing_acceptances(audit_event_id, transition_id);
    SQL
  end

  def create_audit_receipt_contract!
    execute <<~SQL
      CREATE FUNCTION public.audit_evidence_order_transition_receipt_matches(
        p_event_id uuid,
        p_organization_id uuid,
        p_actor_id uuid,
        p_session_id uuid,
        p_correlation_id uuid,
        p_branch_id uuid,
        p_order_id uuid,
        p_operation varchar,
        p_capability varchar,
        p_authority_kind varchar,
        p_role_assignment_reference uuid,
        p_employee_reference uuid,
        p_assurance_reference uuid,
        p_idempotency_key varchar,
        p_before_state jsonb,
        p_after_state jsonb,
        p_transaction_id bigint
      ) RETURNS TABLE(before_state_digest varchar, after_state_digest varchar)
      LANGUAGE sql STABLE SECURITY DEFINER
      SET search_path = pg_catalog, pg_temp
      AS $function$
        SELECT events.metadata->>'before_state_digest', events.metadata->>'after_state_digest'
            FROM public.organization_audit_events AS events
           WHERE events.id = p_event_id
             AND events.organization_id = p_organization_id
             AND events.actor_user_id = p_actor_id
             AND events.actor_session_id = p_session_id
             AND events.correlation_id = p_correlation_id
             AND events.target_type = 'orders.order'
             AND events.target_id = p_order_id
             AND events.producer_key = 'orders.pos_operations'
             AND events.event_version = 1
             AND events.event_type = CASE p_operation
               WHEN 'draft_create' THEN 'orders.order.created'
               WHEN 'item_add' THEN 'orders.order.item_added'
               WHEN 'item_update' THEN 'orders.order.item_quantity_changed'
               WHEN 'item_remove' THEN 'orders.order.item_removed'
               WHEN 'draft_reprice' THEN 'orders.order.draft_repriced'
               WHEN 'confirm' THEN 'orders.order.confirmed'
             END
             AND events.idempotency_key =
               'orders/' || p_operation || '/' || p_order_id || '/' ||
               encode(sha256(convert_to(p_idempotency_key, 'UTF8')), 'hex')
             AND events.outcome = 'succeeded'
             AND events.metadata->>'operation' = p_operation
             AND events.metadata->>'branch_reference' = p_branch_id::text
             AND events.metadata->>'capability' = p_capability
             AND events.metadata->>'authority_kind' = p_authority_kind
             AND events.metadata->>'role_assignment_reference' = p_role_assignment_reference::text
             AND events.metadata->>'employee_reference' = COALESCE(p_employee_reference::text, 'none')
             AND events.metadata->>'assurance_reference' = COALESCE(p_assurance_reference::text, 'none')
             AND events.metadata->>'authorization_reference' = p_correlation_id::text
             AND (events.metadata->>'before_state')::jsonb = p_before_state
             AND (events.metadata->>'after_state')::jsonb = p_after_state
             AND events.metadata->>'before_state_digest' = encode(
               sha256(convert_to(events.metadata->>'before_state', 'UTF8')), 'hex'
             )
             AND events.metadata->>'after_state_digest' = encode(
               sha256(convert_to(events.metadata->>'after_state', 'UTF8')), 'hex'
             )
             AND events.xmin::text::bigint = mod(p_transaction_id, 4294967296);
      $function$;

      REVOKE ALL ON FUNCTION public.audit_evidence_order_transition_receipt_matches(
        uuid, uuid, uuid, uuid, uuid, uuid, uuid, varchar, varchar, varchar,
        uuid, uuid, uuid, varchar, jsonb, jsonb, bigint
      ) FROM PUBLIC;
    SQL
  end

  def create_transition_boundary!
    create_open_function!
    create_catalog_validation_function!
    create_capture_function!
    create_evidence_function!
    create_completion_function!
  end

  def create_open_function!
    execute <<~SQL
      CREATE FUNCTION public.order_open_commercial_transition(
        p_operation_type varchar,
        p_session_secret varchar,
        p_organization_id uuid,
        p_branch_id uuid,
        p_order_id uuid,
        p_order_item_id uuid,
        p_actor_id uuid,
        p_session_id uuid,
        p_correlation_id uuid,
        p_capability varchar,
        p_authority_kind varchar,
        p_role_assignment_reference uuid,
        p_employee_reference uuid,
        p_assurance_reference uuid,
        p_authorized_at timestamptz,
        p_idempotency_key varchar,
        p_request_fingerprint varchar
      ) RETURNS uuid
      LANGUAGE plpgsql VOLATILE SECURITY DEFINER
      SET search_path = pg_catalog, pg_temp
      AS $function$
      DECLARE
        context_id uuid := gen_random_uuid();
        role_record public.role_assignments%ROWTYPE;
        opening_order_version integer;
      BEGIN
        IF p_operation_type NOT IN (
          'draft_create', 'item_add', 'item_update', 'item_remove', 'draft_reprice', 'confirm'
        )
          OR p_capability <> (CASE p_operation_type
            WHEN 'draft_create' THEN 'pos.orders.create'
            WHEN 'confirm' THEN 'pos.orders.confirm'
            ELSE 'pos.orders.update'
          END)
          OR p_authority_kind NOT IN ('owner', 'branch_manager', 'staff') THEN
          RAISE EXCEPTION 'Order commercial operation is not approved' USING ERRCODE = '42501';
        END IF;

        PERFORM 1
          FROM public.authentication_sessions AS sessions
          JOIN public.users AS users ON users.id = sessions.user_id
         WHERE sessions.id = p_session_id
           AND sessions.user_id = p_actor_id
           AND sessions.secret_verifier_digest = encode(
             sha256(convert_to(p_session_secret, 'UTF8')), 'hex'
           )
           AND sessions.revoked_at IS NULL
           AND statement_timestamp() < sessions.idle_expires_at
           AND statement_timestamp() < sessions.absolute_expires_at
           AND users.organization_id = p_organization_id
           AND users.status = 'active'
         FOR SHARE OF sessions, users;
        IF NOT FOUND THEN
          RAISE EXCEPTION 'Verified live Session is required for Order transition'
            USING ERRCODE = '42501';
        END IF;

        SELECT roles.* INTO STRICT role_record
          FROM public.role_assignments AS roles
         WHERE roles.id = p_role_assignment_reference
           AND roles.user_id = p_actor_id
           AND roles.organization_id = p_organization_id
           AND roles.role_code = p_authority_kind
           AND roles.effective_from <= statement_timestamp()
           AND (roles.effective_until IS NULL OR roles.effective_until > statement_timestamp())
           AND (roles.terminated_at IS NULL OR roles.terminated_at > statement_timestamp())
         FOR SHARE;
        IF (p_authority_kind = 'owner' AND (role_record.brand_id IS NOT NULL OR role_record.branch_id IS NOT NULL))
          OR (p_authority_kind <> 'owner' AND role_record.branch_id IS DISTINCT FROM p_branch_id) THEN
          RAISE EXCEPTION 'Effective scoped Order role is required' USING ERRCODE = '42501';
        END IF;

        IF p_authority_kind IN ('owner', 'branch_manager') THEN
          PERFORM 1 FROM public.session_mfa_assurances AS assurances
           WHERE assurances.id = p_assurance_reference
             AND assurances.session_id = p_session_id
             AND assurances.user_id = p_actor_id
             AND assurances.organization_id = p_organization_id
             AND assurances.action_code = p_capability
             AND assurances.branch_id IS NOT DISTINCT FROM
               CASE WHEN p_authority_kind = 'owner' THEN NULL ELSE p_branch_id END
             AND assurances.verified_at <= statement_timestamp()
             AND assurances.expires_at > statement_timestamp()
             AND assurances.invalidated_at IS NULL
           FOR SHARE;
          IF NOT FOUND THEN
            RAISE EXCEPTION 'Exact active MFA assurance is required for Order transition'
              USING ERRCODE = '42501';
          END IF;
        ELSIF p_assurance_reference IS NOT NULL THEN
          RAISE EXCEPTION 'Staff Order transition must not invent MFA provenance'
            USING ERRCODE = '42501';
        END IF;

        IF p_authority_kind = 'owner' THEN
          IF p_employee_reference IS NOT NULL THEN
            RAISE EXCEPTION 'Owner Order transition must not invent Workforce provenance'
              USING ERRCODE = '42501';
          END IF;
        ELSE
          PERFORM 1
            FROM public.user_employee_links AS links
            JOIN public.employees AS employees
              ON employees.id = links.employee_id
             AND employees.organization_id = links.organization_id
           WHERE links.user_id = p_actor_id
             AND links.employee_id = p_employee_reference
             AND links.organization_id = p_organization_id
             AND links.effective_from <= statement_timestamp()
             AND (links.effective_until IS NULL OR links.effective_until > statement_timestamp())
             AND (links.terminated_at IS NULL OR links.terminated_at > statement_timestamp())
           FOR SHARE OF links, employees;
          IF NOT FOUND OR NOT EXISTS (
            SELECT 1 FROM public.employee_branch_assignments AS assignments
             WHERE assignments.employee_id = p_employee_reference
               AND assignments.organization_id = p_organization_id
               AND assignments.branch_id = p_branch_id
               AND assignments.effective_from <= statement_timestamp()
               AND (assignments.effective_until IS NULL OR assignments.effective_until > statement_timestamp())
               AND (assignments.terminated_at IS NULL OR assignments.terminated_at > statement_timestamp())
          ) THEN
            RAISE EXCEPTION 'Effective Workforce scope is required for Order transition'
              USING ERRCODE = '42501';
          END IF;
        END IF;

        PERFORM 1
          FROM public.branches AS branches
          JOIN public.brands AS brands ON brands.id = branches.brand_id
         WHERE branches.id = p_branch_id
           AND brands.organization_id = p_organization_id;
        IF NOT FOUND THEN
          RAISE EXCEPTION 'Order transition Branch scope is invalid' USING ERRCODE = '42501';
        END IF;

        IF p_operation_type = 'draft_create' THEN
          IF p_order_item_id IS NOT NULL OR EXISTS (
            SELECT 1 FROM public.orders WHERE id = p_order_id
          ) OR EXISTS (
            SELECT 1 FROM public.orders
             WHERE branch_id = p_branch_id
               AND creation_idempotency_key = p_idempotency_key
          ) THEN
            RAISE EXCEPTION 'Draft creation transition scope is invalid' USING ERRCODE = '42501';
          END IF;
        ELSE
          SELECT orders.lock_version INTO opening_order_version
            FROM public.orders AS orders
           WHERE orders.id = p_order_id
             AND orders.branch_id = p_branch_id
             AND orders.status = 'draft'
             AND orders.commercial_schema_version = 2
           FOR UPDATE;
          IF NOT FOUND THEN
            RAISE EXCEPTION 'Order transition scope is invalid' USING ERRCODE = '42501';
          END IF;

          IF p_operation_type IN ('item_update', 'item_remove') THEN
            IF p_order_item_id IS NULL THEN
              RAISE EXCEPTION 'Order transition Item identity is required' USING ERRCODE = '42501';
            END IF;
            PERFORM 1
              FROM public.order_items AS items
             WHERE items.id = p_order_item_id
               AND items.order_id = p_order_id
             FOR UPDATE;
            IF NOT FOUND THEN
              RAISE EXCEPTION 'Order transition item scope is invalid' USING ERRCODE = '42501';
            END IF;
          ELSIF p_operation_type = 'item_add' THEN
            IF p_order_item_id IS NULL OR EXISTS (
              SELECT 1 FROM public.order_item_ownerships
               WHERE order_item_id = p_order_item_id
            ) THEN
              RAISE EXCEPTION 'Item-add transition identity is invalid' USING ERRCODE = '42501';
            END IF;
          ELSIF p_order_item_id IS NOT NULL THEN
            RAISE EXCEPTION 'Order-level transition must not name an Item' USING ERRCODE = '42501';
          END IF;
        END IF;

        INSERT INTO public.order_commercial_transition_contexts (
          id, backend_pid, transaction_id, operation_type, capability, authority_kind,
          organization_id, branch_id, order_id, order_item_id, actor_id, session_id,
          correlation_id, role_assignment_reference, employee_reference, assurance_reference,
          idempotency_key, request_fingerprint, authorized_at, opened_at, authorization_locked,
          order_version_at_open
        ) VALUES (
          context_id, pg_backend_pid(), txid_current(), p_operation_type, p_capability, p_authority_kind,
          p_organization_id, p_branch_id, p_order_id, p_order_item_id, p_actor_id, p_session_id,
          p_correlation_id, p_role_assignment_reference, p_employee_reference, p_assurance_reference,
          p_idempotency_key, p_request_fingerprint, p_authorized_at, statement_timestamp(), true,
          opening_order_version
        );
        RETURN context_id;
      EXCEPTION
        WHEN no_data_found OR too_many_rows THEN
          RAISE EXCEPTION 'One exact Order authorization context is required'
            USING ERRCODE = '42501';
      END;
      $function$;

      REVOKE ALL ON FUNCTION public.order_open_commercial_transition(
        varchar, varchar, uuid, uuid, uuid, uuid, uuid, uuid, uuid, varchar, varchar,
        uuid, uuid, uuid, timestamptz, varchar, varchar
      ) FROM PUBLIC;
    SQL
  end

  def create_catalog_validation_function!
    execute <<~SQL
      CREATE FUNCTION public.order_catalog_terms_are_eligible(
        p_organization_id uuid,
        p_branch_id uuid,
        p_item public.order_items,
        p_validate_fingerprint boolean
      ) RETURNS boolean
      LANGUAGE plpgsql STABLE SECURITY DEFINER
      SET search_path = pg_catalog, pg_temp
      AS $function$
      DECLARE
        expected_modifier_snapshot jsonb;
        serialized_modifier_snapshot text;
        semantic_evidence text;
      BEGIN
        IF p_item.quote_evaluated_at > statement_timestamp()
          OR p_item.quote_accepted_at < p_item.quote_evaluated_at
          OR p_item.quote_accepted_at > statement_timestamp() THEN
          RETURN false;
        END IF;

        IF NOT EXISTS (
          SELECT 1
            FROM public.catalog_price_versions AS prices
            JOIN public.product_variants AS variants
              ON variants.id = p_item.variant_id AND variants.lifecycle_status = 'active'
            JOIN public.products AS products
              ON products.id = p_item.product_id
             AND products.id = variants.product_id
             AND products.lifecycle_status = 'active'
            JOIN public.categories AS categories
              ON categories.id = p_item.category_id
             AND categories.id = products.category_id
             AND categories.lifecycle_status = 'active'
            JOIN public.branches AS branches ON branches.id = p_branch_id
            JOIN public.brands AS brands
              ON brands.id = branches.brand_id AND brands.organization_id = p_organization_id
            JOIN public.catalog_branch_assortments AS assortment
              ON assortment.organization_id = p_organization_id
             AND assortment.brand_id = brands.id
             AND assortment.branch_id = p_branch_id
             AND assortment.variant_id = variants.id
             AND assortment.included AND assortment.available
            JOIN public.catalog_branch_menus AS menu
              ON menu.organization_id = p_organization_id
             AND menu.brand_id = brands.id
             AND menu.branch_id = p_branch_id
             AND menu.publication_status = 'published'
           WHERE prices.id = p_item.price_version_id
             AND prices.organization_id = p_organization_id
             AND prices.brand_id = brands.id
             AND prices.branch_id = p_branch_id
             AND prices.variant_id = p_item.variant_id
             AND prices.lifecycle_status = 'published'
             AND prices.publication_decision_reference = p_item.publication_decision_reference
             AND prices.amount_minor = p_item.unit_price_amount
             AND prices.currency_code = p_item.currency_code
             AND prices.effective_from <= statement_timestamp()
             AND (prices.effective_until IS NULL OR prices.effective_until > statement_timestamp())
             AND categories.name = p_item.category_name_snapshot
             AND products.name = p_item.product_name_snapshot
             AND variants.name = p_item.variant_name_snapshot
             AND menu.publication_revision = p_item.menu_revision
             AND 1 = (
               SELECT count(*)
                 FROM public.catalog_price_versions AS effective_prices
                WHERE effective_prices.organization_id = p_organization_id
                  AND effective_prices.brand_id = brands.id
                  AND effective_prices.branch_id = p_branch_id
                  AND effective_prices.variant_id = p_item.variant_id
                  AND effective_prices.lifecycle_status = 'published'
                  AND effective_prices.effective_from <= statement_timestamp()
                  AND (effective_prices.effective_until IS NULL
                    OR effective_prices.effective_until > statement_timestamp())
             )
        ) THEN
          RETURN false;
        END IF;

        IF EXISTS (
          WITH applicable AS (
            SELECT DISTINCT ON (applications.modifier_group_id)
              applications.modifier_group_id, applications.position
            FROM public.catalog_modifier_applications AS applications
            JOIN public.branches AS branches ON branches.id = p_branch_id
            WHERE applications.brand_id = branches.brand_id
              AND applications.product_id = p_item.product_id
              AND applications.enabled
              AND (applications.variant_id IS NULL OR applications.variant_id = p_item.variant_id)
            ORDER BY applications.modifier_group_id,
              applications.position DESC, applications.id DESC
          )
          SELECT 1
          FROM applicable
          LEFT JOIN public.catalog_modifier_groups AS groups
            ON groups.id = applicable.modifier_group_id
           AND groups.lifecycle_status = 'active'
          WHERE groups.id IS NULL OR (
            SELECT count(*)
            FROM public.catalog_modifier_options AS options
            WHERE options.modifier_group_id = groups.id
              AND options.lifecycle_status = 'active'
          ) < groups.minimum_selections
        ) THEN
          RETURN false;
        END IF;

        IF EXISTS (
          SELECT 1
          FROM jsonb_array_elements(p_item.modifier_snapshot) AS entries(value)
          WHERE jsonb_typeof(entries.value) <> 'object'
             OR (SELECT count(*) FROM jsonb_object_keys(entries.value)) <> 4
             OR NOT entries.value ?& ARRAY['group_id', 'group_name', 'option_id', 'option_name']
        ) THEN
          RETURN false;
        END IF;

        IF EXISTS (
          WITH applicable AS (
            SELECT DISTINCT ON (applications.modifier_group_id)
              applications.modifier_group_id, applications.position
            FROM public.catalog_modifier_applications AS applications
            JOIN public.branches AS branches ON branches.id = p_branch_id
            WHERE applications.brand_id = branches.brand_id
              AND applications.product_id = p_item.product_id
              AND applications.enabled
              AND (applications.variant_id IS NULL OR applications.variant_id = p_item.variant_id)
            ORDER BY applications.modifier_group_id,
              applications.position DESC, applications.id DESC
          ), entries AS (
            SELECT value, ordinality
            FROM jsonb_array_elements(p_item.modifier_snapshot) WITH ORDINALITY
          )
          SELECT 1
          FROM entries
          WHERE NOT EXISTS (
            SELECT 1
            FROM applicable
            JOIN public.catalog_modifier_groups AS groups
              ON groups.id = applicable.modifier_group_id
             AND groups.lifecycle_status = 'active'
            JOIN public.catalog_modifier_options AS options
              ON options.modifier_group_id = groups.id
             AND options.lifecycle_status = 'active'
            WHERE groups.id = (entries.value->>'group_id')::uuid
              AND groups.name = entries.value->>'group_name'
              AND options.id = (entries.value->>'option_id')::uuid
              AND options.name = entries.value->>'option_name'
          )
        ) THEN
          RETURN false;
        END IF;

        IF EXISTS (
          SELECT 1
          FROM jsonb_array_elements(p_item.modifier_snapshot) AS entries(value)
          GROUP BY entries.value->>'group_id', entries.value->>'option_id'
          HAVING count(*) <> 1
        ) THEN
          RETURN false;
        END IF;

        IF EXISTS (
          WITH applicable AS (
            SELECT DISTINCT ON (applications.modifier_group_id)
              applications.modifier_group_id
            FROM public.catalog_modifier_applications AS applications
            JOIN public.branches AS branches ON branches.id = p_branch_id
            WHERE applications.brand_id = branches.brand_id
              AND applications.product_id = p_item.product_id
              AND applications.enabled
              AND (applications.variant_id IS NULL OR applications.variant_id = p_item.variant_id)
            ORDER BY applications.modifier_group_id,
              applications.position DESC, applications.id DESC
          )
          SELECT 1
          FROM applicable
          JOIN public.catalog_modifier_groups AS groups
            ON groups.id = applicable.modifier_group_id
          LEFT JOIN LATERAL (
            SELECT count(*) AS selection_count
            FROM jsonb_array_elements(p_item.modifier_snapshot) AS entries(value)
            WHERE entries.value->>'group_id' = groups.id::text
          ) AS selections ON true
          WHERE selections.selection_count NOT BETWEEN
            groups.minimum_selections AND groups.maximum_selections
        ) THEN
          RETURN false;
        END IF;

        WITH applicable AS (
          SELECT DISTINCT ON (applications.modifier_group_id)
            applications.modifier_group_id, applications.position
          FROM public.catalog_modifier_applications AS applications
          JOIN public.branches AS branches ON branches.id = p_branch_id
          WHERE applications.brand_id = branches.brand_id
            AND applications.product_id = p_item.product_id
            AND applications.enabled
            AND (applications.variant_id IS NULL OR applications.variant_id = p_item.variant_id)
          ORDER BY applications.modifier_group_id,
            applications.position DESC, applications.id DESC
        ), selected AS (
          SELECT groups.id AS group_id, groups.name AS group_name,
            applicable.position AS application_position,
            options.id AS option_id, options.name AS option_name,
            options.position AS option_position
          FROM jsonb_array_elements(p_item.modifier_snapshot) AS entries(value)
          JOIN applicable
            ON applicable.modifier_group_id = (entries.value->>'group_id')::uuid
          JOIN public.catalog_modifier_groups AS groups ON groups.id = applicable.modifier_group_id
          JOIN public.catalog_modifier_options AS options
            ON options.id = (entries.value->>'option_id')::uuid
           AND options.modifier_group_id = groups.id
        )
        SELECT COALESCE(
          jsonb_agg(
            jsonb_build_object(
              'group_id', group_id, 'group_name', group_name,
              'option_id', option_id, 'option_name', option_name
            ) ORDER BY application_position, group_id, option_position, option_id
          ),
          '[]'::jsonb
        ) INTO expected_modifier_snapshot
        FROM selected;

        IF expected_modifier_snapshot <> p_item.modifier_snapshot THEN
          RETURN false;
        END IF;
        IF NOT p_validate_fingerprint THEN
          RETURN true;
        END IF;

        SELECT '[' || COALESCE(string_agg(
          '{"group_id":' || to_json(entries.value->>'group_id')::text ||
          ',"group_name":' || to_json(entries.value->>'group_name')::text ||
          ',"option_id":' || to_json(entries.value->>'option_id')::text ||
          ',"option_name":' || to_json(entries.value->>'option_name')::text || '}',
          ',' ORDER BY entries.ordinality
        ), '') || ']'
          INTO serialized_modifier_snapshot
          FROM jsonb_array_elements(p_item.modifier_snapshot) WITH ORDINALITY AS entries(value, ordinality);

        semantic_evidence :=
          '{"branch_id":' || to_json(p_branch_id::text)::text ||
          ',"category_id":' || to_json(p_item.category_id::text)::text ||
          ',"category_name":' || to_json(p_item.category_name_snapshot)::text ||
          ',"product_id":' || to_json(p_item.product_id::text)::text ||
          ',"product_name":' || to_json(p_item.product_name_snapshot)::text ||
          ',"variant_id":' || to_json(p_item.variant_id::text)::text ||
          ',"variant_name":' || to_json(p_item.variant_name_snapshot)::text ||
          ',"modifier_snapshot":' || serialized_modifier_snapshot ||
          ',"price_version_id":' || to_json(p_item.price_version_id::text)::text ||
          ',"publication_decision_reference":' ||
            to_json(p_item.publication_decision_reference::text)::text ||
          ',"unit_price_amount":' || p_item.unit_price_amount::text ||
          ',"currency_code":' || to_json(p_item.currency_code)::text ||
          ',"menu_revision":' || p_item.menu_revision::text || '}';

        RETURN p_item.quote_evidence_fingerprint = encode(
          sha256(convert_to(semantic_evidence, 'UTF8')), 'hex'
        );
      EXCEPTION
        WHEN invalid_text_representation OR data_exception THEN
          RETURN false;
      END;
      $function$;

      REVOKE ALL ON FUNCTION public.order_catalog_terms_are_eligible(
        uuid, uuid, public.order_items, boolean
      ) FROM PUBLIC;
    SQL
  end

  def create_capture_function!
    execute <<~SQL
      CREATE FUNCTION public.protect_order_creation_identity()
      RETURNS trigger
      LANGUAGE plpgsql VOLATILE SECURITY DEFINER
      SET search_path = pg_catalog, pg_temp
      AS $function$
      DECLARE
        table_owner name;
      BEGIN
        SELECT roles.rolname INTO table_owner
          FROM pg_class AS tables
          JOIN pg_roles AS roles ON roles.oid = tables.relowner
         WHERE tables.oid = TG_RELID;
        IF session_user = table_owner OR pg_has_role(session_user, table_owner, 'MEMBER') THEN
          RETURN NEW;
        END IF;

        IF ROW(
          OLD.id, OLD.branch_id, OLD.created_by_actor_id,
          OLD.creation_idempotency_key, OLD.creation_request_fingerprint
        ) IS DISTINCT FROM ROW(
          NEW.id, NEW.branch_id, NEW.created_by_actor_id,
          NEW.creation_idempotency_key, NEW.creation_request_fingerprint
        ) THEN
          RAISE EXCEPTION 'Order creation identity is immutable' USING ERRCODE = '42501';
        END IF;
        RETURN NEW;
      END;
      $function$;

      CREATE FUNCTION public.validate_new_order_item_catalog_terms()
      RETURNS trigger
      LANGUAGE plpgsql VOLATILE SECURITY DEFINER
      SET search_path = pg_catalog, pg_temp
      AS $function$
      DECLARE
        table_owner name;
        owning_organization_id uuid;
        owning_branch_id uuid;
        context_record public.order_commercial_transition_contexts%ROWTYPE;
      BEGIN
        SELECT roles.rolname INTO table_owner
          FROM pg_class AS tables
          JOIN pg_roles AS roles ON roles.oid = tables.relowner
         WHERE tables.oid = TG_RELID;
        IF session_user = table_owner OR pg_has_role(session_user, table_owner, 'MEMBER') THEN
          RETURN NEW;
        END IF;

        SELECT brands.organization_id, orders.branch_id
          INTO STRICT owning_organization_id, owning_branch_id
          FROM public.orders AS orders
          JOIN public.branches AS branches ON branches.id = orders.branch_id
          JOIN public.brands AS brands ON brands.id = branches.brand_id
         WHERE orders.id = NEW.order_id
           AND orders.status = 'draft'
           AND orders.commercial_schema_version = 2;

        IF NOT public.order_catalog_terms_are_eligible(
          owning_organization_id, owning_branch_id, NEW, true
        ) THEN
          RAISE EXCEPTION 'New Order Item requires exact eligible published Catalog evidence'
            USING ERRCODE = '42501';
        END IF;

        SELECT * INTO STRICT context_record
          FROM public.order_commercial_transition_contexts
         WHERE backend_pid = pg_backend_pid()
           AND transaction_id = txid_current()
           AND operation_type = 'item_add'
           AND order_id = NEW.order_id
           AND order_item_id = NEW.id
           AND branch_id = owning_branch_id
           AND organization_id = owning_organization_id
           AND authorization_locked
           AND completed_at IS NULL;
        UPDATE public.order_commercial_transition_contexts
           SET before_state = 'null'::jsonb,
               after_state = jsonb_build_object(
                 'item_id', NEW.id, 'variant_id', NEW.variant_id,
                 'price_version_id', NEW.price_version_id,
                 'publication_decision_reference', NEW.publication_decision_reference,
                 'evidence_fingerprint', NEW.quote_evidence_fingerprint,
                 'quantity', NEW.quantity, 'unit_price_amount', NEW.unit_price_amount,
                 'line_total_amount', NEW.line_total_amount, 'currency_code', NEW.currency_code
               )
         WHERE id = context_record.id;
        RETURN NEW;
      EXCEPTION
        WHEN no_data_found OR too_many_rows THEN
          RAISE EXCEPTION 'New Order Item scope is invalid' USING ERRCODE = '42501';
      END;
      $function$;

      CREATE FUNCTION public.capture_order_commercial_transition()
      RETURNS trigger
      LANGUAGE plpgsql VOLATILE SECURITY DEFINER
      SET search_path = pg_catalog, pg_temp
      AS $function$
      DECLARE
        table_owner name;
        context_record public.order_commercial_transition_contexts%ROWTYPE;
        sequence_number integer;
        old_state jsonb;
        new_state jsonb;
      BEGIN
        SELECT roles.rolname INTO table_owner
          FROM pg_class AS tables
          JOIN pg_roles AS roles ON roles.oid = tables.relowner
         WHERE tables.oid = TG_RELID;
        IF session_user = table_owner OR pg_has_role(session_user, table_owner, 'MEMBER') THEN
          RETURN NEW;
        END IF;

        IF ROW(
          OLD.variant_id, OLD.price_version_id, OLD.publication_decision_reference,
          OLD.quote_evidence_fingerprint, OLD.unit_price_amount, OLD.currency_code,
          OLD.quantity, OLD.line_total_amount, OLD.menu_revision,
          OLD.category_id, OLD.category_name_snapshot,
          OLD.product_id, OLD.product_name_snapshot,
          OLD.variant_name_snapshot, OLD.modifier_snapshot,
          OLD.quote_evaluated_at, OLD.quote_accepted_at
        ) IS NOT DISTINCT FROM ROW(
          NEW.variant_id, NEW.price_version_id, NEW.publication_decision_reference,
          NEW.quote_evidence_fingerprint, NEW.unit_price_amount, NEW.currency_code,
          NEW.quantity, NEW.line_total_amount, NEW.menu_revision,
          NEW.category_id, NEW.category_name_snapshot,
          NEW.product_id, NEW.product_name_snapshot,
          NEW.variant_name_snapshot, NEW.modifier_snapshot,
          NEW.quote_evaluated_at, NEW.quote_accepted_at
        ) THEN
          RETURN NEW;
        END IF;

        SELECT * INTO STRICT context_record
          FROM public.order_commercial_transition_contexts
         WHERE backend_pid = pg_backend_pid()
           AND transaction_id = txid_current()
           AND authorization_locked
           AND completed_at IS NULL;
        IF context_record.order_id <> NEW.order_id OR context_record.branch_id <> (
          SELECT branch_id FROM public.orders WHERE id = NEW.order_id
        ) OR (context_record.order_item_id IS NOT NULL
          AND context_record.order_item_id <> NEW.id) THEN
          RAISE EXCEPTION 'Order commercial transition scope mismatch' USING ERRCODE = '42501';
        END IF;

        IF context_record.operation_type = 'item_update' AND (
          OLD.quantity = NEW.quantity
          OR ROW(
            OLD.variant_id, OLD.price_version_id, OLD.publication_decision_reference,
            OLD.quote_evidence_fingerprint, OLD.unit_price_amount, OLD.currency_code,
            OLD.menu_revision, OLD.category_id, OLD.product_id, OLD.modifier_snapshot,
            OLD.category_name_snapshot, OLD.product_name_snapshot,
            OLD.variant_name_snapshot, OLD.quote_evaluated_at, OLD.quote_accepted_at
          ) IS DISTINCT FROM ROW(
            NEW.variant_id, NEW.price_version_id, NEW.publication_decision_reference,
            NEW.quote_evidence_fingerprint, NEW.unit_price_amount, NEW.currency_code,
            NEW.menu_revision, NEW.category_id, NEW.product_id, NEW.modifier_snapshot,
            NEW.category_name_snapshot, NEW.product_name_snapshot,
            NEW.variant_name_snapshot, NEW.quote_evaluated_at, NEW.quote_accepted_at
          )
        ) THEN
          RAISE EXCEPTION 'Quantity operation cannot replace accepted Catalog terms'
            USING ERRCODE = '42501';
        ELSIF context_record.operation_type = 'draft_reprice' AND OLD.quantity <> NEW.quantity THEN
          RAISE EXCEPTION 'Repricing operation cannot change quantity' USING ERRCODE = '42501';
        END IF;

        IF NOT public.order_catalog_terms_are_eligible(
          context_record.organization_id, context_record.branch_id, NEW,
          true
        ) THEN
          RAISE EXCEPTION 'Order transition requires eligible published Catalog evidence'
            USING ERRCODE = '42501';
        END IF;

        SELECT COALESCE(MAX(acceptance_sequence), 0) + 1 INTO sequence_number
          FROM public.order_repricing_acceptances
         WHERE order_item_id = NEW.id;

        old_state := jsonb_build_object(
          'item_id', OLD.id, 'variant_id', OLD.variant_id,
          'price_version_id', OLD.price_version_id,
          'publication_decision_reference', OLD.publication_decision_reference,
          'evidence_fingerprint', OLD.quote_evidence_fingerprint,
          'quantity', OLD.quantity, 'unit_price_amount', OLD.unit_price_amount,
          'line_total_amount', OLD.line_total_amount, 'currency_code', OLD.currency_code
        );
        new_state := jsonb_build_object(
          'item_id', NEW.id, 'variant_id', NEW.variant_id,
          'price_version_id', NEW.price_version_id,
          'publication_decision_reference', NEW.publication_decision_reference,
          'evidence_fingerprint', NEW.quote_evidence_fingerprint,
          'quantity', NEW.quantity, 'unit_price_amount', NEW.unit_price_amount,
          'line_total_amount', NEW.line_total_amount, 'currency_code', NEW.currency_code
        );

        INSERT INTO public.order_commercial_transition_attempts (
          id, context_id, branch_id, order_id, order_item_id, acceptance_sequence,
          item_created_at, before_variant_id, after_variant_id,
          before_price_version_id, after_price_version_id,
          before_evidence_fingerprint, after_evidence_fingerprint,
          before_unit_price_amount, after_unit_price_amount,
          before_publication_decision_reference, after_publication_decision_reference,
          before_currency_code, after_currency_code, before_quantity, after_quantity,
          before_line_total_amount, after_line_total_amount, before_state, after_state, captured_at
        ) VALUES (
          gen_random_uuid(), context_record.id, context_record.branch_id, NEW.order_id, NEW.id,
          sequence_number, NEW.created_at, OLD.variant_id, NEW.variant_id,
          OLD.price_version_id, NEW.price_version_id,
          OLD.quote_evidence_fingerprint, NEW.quote_evidence_fingerprint,
          OLD.unit_price_amount, NEW.unit_price_amount,
          OLD.publication_decision_reference, NEW.publication_decision_reference,
          OLD.currency_code, NEW.currency_code, OLD.quantity, NEW.quantity,
          OLD.line_total_amount, NEW.line_total_amount, old_state, new_state, statement_timestamp()
        );
        RETURN NEW;
      EXCEPTION
        WHEN no_data_found OR too_many_rows THEN
          RAISE EXCEPTION 'One exact Order commercial transition context is required'
            USING ERRCODE = '42501';
      END;
      $function$;

      CREATE FUNCTION public.capture_order_audit_transition()
      RETURNS trigger
      LANGUAGE plpgsql VOLATILE SECURITY DEFINER
      SET search_path = pg_catalog, pg_temp
      AS $function$
      DECLARE
        table_owner name;
        context_record public.order_commercial_transition_contexts%ROWTYPE;
        expected_operation varchar;
        old_state jsonb;
        new_state jsonb;
      BEGIN
        SELECT roles.rolname INTO table_owner
          FROM pg_class AS tables
          JOIN pg_roles AS roles ON roles.oid = tables.relowner
         WHERE tables.oid = TG_RELID;
        IF session_user = table_owner OR pg_has_role(session_user, table_owner, 'MEMBER') THEN
          RETURN NEW;
        END IF;

        IF TG_OP = 'INSERT' THEN
          expected_operation := 'draft_create';
          old_state := 'null'::jsonb;
          new_state := jsonb_build_object(
            'status', NEW.status, 'total_amount', NEW.total_amount,
            'currency_code', NEW.currency_code, 'order_version', NEW.lock_version,
            'item_count', 0
          );
        ELSIF NEW.status = 'confirmed' AND OLD.status = 'draft' THEN
          expected_operation := 'confirm';
          old_state := jsonb_build_object(
            'status', OLD.status, 'total_amount', OLD.total_amount,
            'currency_code', OLD.currency_code, 'order_version', OLD.lock_version,
            'item_count', (SELECT count(*) FROM public.order_items WHERE order_id = OLD.id)
          );
          new_state := jsonb_build_object(
            'status', NEW.status, 'total_amount', NEW.total_amount,
            'currency_code', NEW.currency_code, 'order_version', NEW.lock_version,
            'item_count', (SELECT count(*) FROM public.order_items WHERE order_id = NEW.id)
          );
        ELSE
          IF EXISTS (
            SELECT 1
              FROM public.order_commercial_transition_contexts AS contexts
             WHERE contexts.backend_pid = pg_backend_pid()
               AND contexts.transaction_id = txid_current()
               AND contexts.operation_type = 'draft_create'
               AND contexts.authorization_locked
               AND contexts.completed_at IS NULL
          ) THEN
            RAISE EXCEPTION 'Draft creation cannot resolve through an existing Order'
              USING ERRCODE = '42501';
          END IF;
          RETURN NEW;
        END IF;

        SELECT * INTO STRICT context_record
          FROM public.order_commercial_transition_contexts
         WHERE backend_pid = pg_backend_pid()
           AND transaction_id = txid_current()
           AND operation_type = expected_operation
           AND order_id = NEW.id
           AND branch_id = NEW.branch_id
           AND (TG_OP <> 'INSERT' OR actor_id = NEW.created_by_actor_id)
           AND authorization_locked
           AND completed_at IS NULL;

        IF expected_operation = 'draft_create' AND (
          NEW.creation_idempotency_key <> context_record.idempotency_key
          OR NEW.creation_request_fingerprint <> context_record.request_fingerprint
          OR NEW.commercial_schema_version <> 2
          OR NEW.status <> 'draft'
          OR NEW.total_amount <> 0
          OR NEW.lock_version <> 0
        ) THEN
          RAISE EXCEPTION 'Draft creation does not match its authorized Audit context'
            USING ERRCODE = '42501';
        ELSIF expected_operation = 'confirm' AND (
          NEW.confirmation_idempotency_key <> context_record.idempotency_key
          OR NEW.confirmation_request_fingerprint <> context_record.request_fingerprint
        ) THEN
          RAISE EXCEPTION 'Order confirmation does not match its authorized Audit context'
            USING ERRCODE = '42501';
        END IF;

        UPDATE public.order_commercial_transition_contexts
           SET before_state = old_state, after_state = new_state
         WHERE id = context_record.id;
        RETURN NEW;
      EXCEPTION
        WHEN no_data_found OR too_many_rows THEN
          RAISE EXCEPTION 'One exact Order Audit transition context is required'
            USING ERRCODE = '42501';
      END;
      $function$;

      CREATE FUNCTION public.capture_order_item_removal()
      RETURNS trigger
      LANGUAGE plpgsql VOLATILE SECURITY DEFINER
      SET search_path = pg_catalog, pg_temp
      AS $function$
      DECLARE
        table_owner name;
        context_record public.order_commercial_transition_contexts%ROWTYPE;
      BEGIN
        SELECT roles.rolname INTO table_owner
          FROM pg_class AS tables
          JOIN pg_roles AS roles ON roles.oid = tables.relowner
         WHERE tables.oid = TG_RELID;
        IF session_user = table_owner OR pg_has_role(session_user, table_owner, 'MEMBER') THEN
          RETURN OLD;
        END IF;

        SELECT * INTO STRICT context_record
          FROM public.order_commercial_transition_contexts
         WHERE backend_pid = pg_backend_pid()
           AND transaction_id = txid_current()
           AND operation_type = 'item_remove'
           AND order_id = OLD.order_id
           AND order_item_id = OLD.id
           AND authorization_locked
           AND completed_at IS NULL;
        UPDATE public.order_commercial_transition_contexts
           SET before_state = jsonb_build_object(
                 'item_id', OLD.id, 'variant_id', OLD.variant_id,
                 'price_version_id', OLD.price_version_id,
                 'publication_decision_reference', OLD.publication_decision_reference,
                 'evidence_fingerprint', OLD.quote_evidence_fingerprint,
                 'quantity', OLD.quantity, 'unit_price_amount', OLD.unit_price_amount,
                 'line_total_amount', OLD.line_total_amount, 'currency_code', OLD.currency_code
               ),
               after_state = 'null'::jsonb
         WHERE id = context_record.id;
        RETURN OLD;
      EXCEPTION
        WHEN no_data_found OR too_many_rows THEN
          RAISE EXCEPTION 'One exact Order Item removal context is required'
            USING ERRCODE = '42501';
      END;
      $function$;

      CREATE FUNCTION public.validate_order_operation_receipt_insert()
      RETURNS trigger
      LANGUAGE plpgsql VOLATILE SECURITY DEFINER
      SET search_path = pg_catalog, pg_temp
      AS $function$
      DECLARE
        table_owner name;
        context_record public.order_commercial_transition_contexts%ROWTYPE;
        current_order_version integer;
      BEGIN
        SELECT roles.rolname INTO table_owner
          FROM pg_class AS tables
          JOIN pg_roles AS roles ON roles.oid = tables.relowner
         WHERE tables.oid = TG_RELID;
        IF session_user = table_owner OR pg_has_role(session_user, table_owner, 'MEMBER') THEN
          RETURN NEW;
        END IF;

        SELECT * INTO STRICT context_record
          FROM public.order_commercial_transition_contexts
         WHERE backend_pid = pg_backend_pid()
           AND transaction_id = txid_current()
           AND operation_type = NEW.operation_type
           AND operation_type IN (
             'draft_create', 'item_add', 'item_update', 'item_remove', 'draft_reprice', 'confirm'
           )
           AND order_id = NEW.order_id
           AND branch_id = NEW.branch_id
           AND idempotency_key = NEW.idempotency_key
           AND request_fingerprint = NEW.request_fingerprint
           AND actor_id = NEW.actor_id
           AND ((operation_type IN ('draft_create', 'draft_reprice', 'confirm')
               AND NEW.result_item_id IS NULL)
             OR (operation_type IN ('item_add', 'item_update', 'item_remove')
               AND order_item_id = NEW.result_item_id))
           AND authorization_locked
           AND completed_at IS NULL;
        SELECT lock_version INTO STRICT current_order_version
          FROM public.orders WHERE id = NEW.order_id;
        IF NEW.result_order_version <> current_order_version
          OR (context_record.operation_type = 'draft_create' AND current_order_version <> 0)
          OR (context_record.operation_type <> 'draft_create'
            AND current_order_version <> context_record.order_version_at_open + 1) THEN
          RAISE EXCEPTION 'Order operation receipt has a stale result version'
            USING ERRCODE = '42501';
        END IF;
        NEW.occurred_at := statement_timestamp();
        RETURN NEW;
      EXCEPTION
        WHEN no_data_found OR too_many_rows THEN
          RAISE EXCEPTION 'Exact current-transaction Order receipt context is required'
            USING ERRCODE = '42501';
      END;
      $function$;

      REVOKE ALL ON FUNCTION public.protect_order_creation_identity() FROM PUBLIC;
      REVOKE ALL ON FUNCTION public.validate_new_order_item_catalog_terms() FROM PUBLIC;
      REVOKE ALL ON FUNCTION public.capture_order_commercial_transition() FROM PUBLIC;
      REVOKE ALL ON FUNCTION public.capture_order_audit_transition() FROM PUBLIC;
      REVOKE ALL ON FUNCTION public.capture_order_item_removal() FROM PUBLIC;
      REVOKE ALL ON FUNCTION public.validate_order_operation_receipt_insert() FROM PUBLIC;
    SQL
  end

  def create_evidence_function!
    execute <<~SQL
      CREATE FUNCTION public.order_commercial_transition_evidence(p_context_id uuid)
      RETURNS TABLE(
        transition_id uuid,
        branch_id uuid,
        order_id uuid,
        order_item_id uuid,
        operation_type varchar,
        idempotency_key varchar,
        acceptance_sequence integer,
        before_price_version_id uuid,
        after_price_version_id uuid,
        before_evidence_fingerprint varchar,
        after_evidence_fingerprint varchar,
        before_unit_price_amount bigint,
        after_unit_price_amount bigint,
        before_publication_decision_reference uuid,
        after_publication_decision_reference uuid,
        currency_code varchar,
        before_quantity integer,
        after_quantity integer,
        actor_id uuid,
        accepted_at timestamptz,
        correlation_id uuid
      )
      LANGUAGE sql STABLE SECURITY DEFINER
      SET search_path = pg_catalog, pg_temp
      AS $function$
        SELECT attempts.id, attempts.branch_id, attempts.order_id, attempts.order_item_id,
          contexts.operation_type, contexts.idempotency_key, attempts.acceptance_sequence,
          attempts.before_price_version_id, attempts.after_price_version_id,
          attempts.before_evidence_fingerprint, attempts.after_evidence_fingerprint,
          attempts.before_unit_price_amount, attempts.after_unit_price_amount,
          attempts.before_publication_decision_reference,
          attempts.after_publication_decision_reference,
          attempts.after_currency_code, attempts.before_quantity, attempts.after_quantity,
          contexts.actor_id, attempts.captured_at, contexts.correlation_id
        FROM public.order_commercial_transition_contexts AS contexts
        JOIN public.order_commercial_transition_attempts AS attempts
          ON attempts.context_id = contexts.id
        WHERE contexts.id = p_context_id
          AND contexts.backend_pid = pg_backend_pid()
          AND contexts.transaction_id = txid_current()
          AND contexts.completed_at IS NULL
        ORDER BY attempts.item_created_at, attempts.order_item_id;
      $function$;

      REVOKE ALL ON FUNCTION public.order_commercial_transition_evidence(uuid) FROM PUBLIC;
    SQL
  end

  def create_completion_function!
    execute <<~SQL
      CREATE FUNCTION public.order_complete_commercial_transition(
        p_context_id uuid,
        p_audit_event_id uuid
      ) RETURNS void
      LANGUAGE plpgsql VOLATILE SECURITY DEFINER
      SET search_path = pg_catalog, pg_temp
      AS $function$
      DECLARE
        context_record public.order_commercial_transition_contexts%ROWTYPE;
        receipt_record public.order_operation_receipts%ROWTYPE;
        expected_before jsonb;
        expected_after jsonb;
        audit_before_digest varchar;
        audit_after_digest varchar;
        audit_event_type varchar;
        expected_changed_item_ids jsonb;
      BEGIN
        SELECT * INTO STRICT context_record
          FROM public.order_commercial_transition_contexts
         WHERE id = p_context_id
           AND backend_pid = pg_backend_pid()
           AND transaction_id = txid_current()
           AND authorization_locked
           AND completed_at IS NULL;

        SELECT * INTO STRICT receipt_record
          FROM public.order_operation_receipts
         WHERE order_id = context_record.order_id
           AND branch_id = context_record.branch_id
           AND operation_type = context_record.operation_type
           AND idempotency_key = context_record.idempotency_key
           AND request_fingerprint = context_record.request_fingerprint
           AND actor_id = context_record.actor_id
           AND result_item_id IS NOT DISTINCT FROM CASE
             WHEN context_record.operation_type IN ('item_add', 'item_update', 'item_remove')
               THEN context_record.order_item_id
             ELSE NULL::uuid
           END
           AND result_order_version = CASE context_record.operation_type
             WHEN 'draft_create' THEN 0
             ELSE context_record.order_version_at_open + 1
           END
           AND result_order_version = (
             SELECT orders.lock_version FROM public.orders AS orders
              WHERE orders.id = context_record.order_id
           )
           AND xmin::text::bigint = mod(context_record.transaction_id, 4294967296)
         FOR SHARE;

        CASE context_record.operation_type
        WHEN 'item_update' THEN
          SELECT attempts.before_state, attempts.after_state
            INTO STRICT expected_before, expected_after
            FROM public.order_commercial_transition_attempts AS attempts
           WHERE attempts.context_id = context_record.id;
          audit_event_type := 'orders.order.item_quantity_changed';
        WHEN 'draft_reprice' THEN
          SELECT jsonb_agg(jsonb_build_object(
                   'item_id', attempts.order_item_id,
                   'price_version_id', attempts.before_price_version_id,
                   'publication_decision_reference', attempts.before_publication_decision_reference,
                   'evidence_fingerprint', attempts.before_evidence_fingerprint,
                   'unit_price_amount', attempts.before_unit_price_amount,
                   'currency_code', attempts.before_currency_code,
                   'quantity', attempts.before_quantity,
                   'sequence', attempts.acceptance_sequence
                 ) ORDER BY attempts.item_created_at, attempts.order_item_id),
                 jsonb_agg(jsonb_build_object(
                   'item_id', attempts.order_item_id,
                   'price_version_id', attempts.after_price_version_id,
                   'publication_decision_reference', attempts.after_publication_decision_reference,
                   'evidence_fingerprint', attempts.after_evidence_fingerprint,
                   'unit_price_amount', attempts.after_unit_price_amount,
                   'currency_code', attempts.after_currency_code,
                   'quantity', attempts.after_quantity,
                   'sequence', attempts.acceptance_sequence
                 ) ORDER BY attempts.item_created_at, attempts.order_item_id)
            INTO expected_before, expected_after
            FROM public.order_commercial_transition_attempts AS attempts
           WHERE attempts.context_id = context_record.id;
          IF expected_before IS NULL OR expected_after IS NULL THEN
            RAISE EXCEPTION 'Order repricing has no database-captured change'
              USING ERRCODE = '42501';
          END IF;
          audit_event_type := 'orders.order.draft_repriced';
        WHEN 'draft_create' THEN
          expected_before := context_record.before_state;
          expected_after := context_record.after_state;
          audit_event_type := 'orders.order.created';
        WHEN 'item_add' THEN
          expected_before := context_record.before_state;
          expected_after := context_record.after_state;
          audit_event_type := 'orders.order.item_added';
        WHEN 'item_remove' THEN
          expected_before := context_record.before_state;
          expected_after := context_record.after_state;
          audit_event_type := 'orders.order.item_removed';
        WHEN 'confirm' THEN
          expected_before := context_record.before_state;
          expected_after := context_record.after_state;
          audit_event_type := 'orders.order.confirmed';
        ELSE
          RAISE EXCEPTION 'Order commercial transition operation is invalid'
            USING ERRCODE = '42501';
        END CASE;

        IF expected_before IS NULL OR expected_after IS NULL THEN
          RAISE EXCEPTION 'Order commercial transition has no database-captured change'
            USING ERRCODE = '42501';
        END IF;

        IF context_record.operation_type = 'draft_reprice' THEN
          SELECT jsonb_agg(attempts.order_item_id::text
                   ORDER BY attempts.item_created_at, attempts.order_item_id)
            INTO expected_changed_item_ids
            FROM public.order_commercial_transition_attempts AS attempts
           WHERE attempts.context_id = context_record.id;
          IF receipt_record.result_metadata <> jsonb_build_object(
            'changed_item_ids', expected_changed_item_ids
          ) THEN
            RAISE EXCEPTION 'Order operation receipt result metadata is invalid'
              USING ERRCODE = '42501';
          END IF;
        ELSIF receipt_record.result_metadata <> '{}'::jsonb THEN
          RAISE EXCEPTION 'Order operation receipt result metadata is invalid'
            USING ERRCODE = '42501';
        END IF;

        IF context_record.operation_type IN ('draft_create', 'confirm') AND NOT EXISTS (
          SELECT 1
            FROM public.orders AS orders
           WHERE orders.id = context_record.order_id
             AND orders.branch_id = context_record.branch_id
             AND orders.xmin::text::bigint = mod(context_record.transaction_id, 4294967296)
             AND (
               context_record.operation_type <> 'draft_create'
               OR (
                 orders.creation_idempotency_key = context_record.idempotency_key
                 AND orders.creation_request_fingerprint = context_record.request_fingerprint
               )
             )
             AND (
               context_record.operation_type <> 'confirm'
               OR (
                 orders.status = 'confirmed'
                 AND orders.confirmation_idempotency_key = context_record.idempotency_key
                 AND orders.confirmation_request_fingerprint = context_record.request_fingerprint
               )
             )
        ) THEN
          RAISE EXCEPTION 'Order transition result does not belong to the current transaction'
            USING ERRCODE = '42501';
        END IF;

        SELECT receipt.before_state_digest, receipt.after_state_digest
          INTO STRICT audit_before_digest, audit_after_digest
          FROM public.audit_evidence_order_transition_receipt_matches(
            p_audit_event_id, context_record.organization_id, context_record.actor_id,
            context_record.session_id, context_record.correlation_id, context_record.branch_id,
            context_record.order_id, context_record.operation_type, context_record.capability,
            context_record.authority_kind, context_record.role_assignment_reference,
            context_record.employee_reference, context_record.assurance_reference,
            context_record.idempotency_key, expected_before, expected_after,
            context_record.transaction_id
          ) AS receipt;

        IF context_record.operation_type IN ('item_update', 'draft_reprice') THEN
          INSERT INTO public.order_repricing_acceptances (
            id, transition_id, organization_id, branch_id, order_id, order_item_id,
            operation_type, idempotency_key, acceptance_sequence,
            before_price_version_id, after_price_version_id,
            before_evidence_fingerprint, after_evidence_fingerprint,
            before_unit_price_amount, after_unit_price_amount,
            before_publication_decision_reference, after_publication_decision_reference,
            currency_code, quantity, before_quantity, after_quantity, actor_id, accepted_at,
            correlation_id, operation_receipt_id, session_id, capability, authority_kind,
            role_assignment_reference, employee_reference, assurance_reference,
            request_fingerprint, before_state_digest, after_state_digest,
            audit_event_id, producer_key, event_type, event_version, created_at, updated_at
          )
          SELECT attempts.id, attempts.id, context_record.organization_id, attempts.branch_id,
            attempts.order_id, attempts.order_item_id, context_record.operation_type,
            context_record.idempotency_key, attempts.acceptance_sequence,
            attempts.before_price_version_id, attempts.after_price_version_id,
            attempts.before_evidence_fingerprint, attempts.after_evidence_fingerprint,
            attempts.before_unit_price_amount, attempts.after_unit_price_amount,
            attempts.before_publication_decision_reference,
            attempts.after_publication_decision_reference, attempts.after_currency_code,
            attempts.after_quantity, attempts.before_quantity, attempts.after_quantity,
            context_record.actor_id, statement_timestamp(), context_record.correlation_id,
            receipt_record.id, context_record.session_id, context_record.capability,
            context_record.authority_kind, context_record.role_assignment_reference,
            context_record.employee_reference, context_record.assurance_reference,
            context_record.request_fingerprint, audit_before_digest, audit_after_digest,
            p_audit_event_id, 'orders.pos_operations', audit_event_type, 1,
            statement_timestamp(), statement_timestamp()
          FROM public.order_commercial_transition_attempts AS attempts
          WHERE attempts.context_id = context_record.id;
        END IF;

        UPDATE public.order_commercial_transition_contexts
           SET audit_event_id = p_audit_event_id,
               completed_at = statement_timestamp()
         WHERE id = context_record.id;
      EXCEPTION
        WHEN no_data_found OR too_many_rows THEN
          RAISE EXCEPTION 'Exact Order transition receipt and evidence are required'
            USING ERRCODE = '42501';
      END;
      $function$;

      REVOKE ALL ON FUNCTION public.order_complete_commercial_transition(uuid, uuid) FROM PUBLIC;
    SQL
  end

  def install_transition_triggers!
    execute <<~SQL
      CREATE FUNCTION public.validate_order_repricing_acceptance_insert()
      RETURNS trigger
      LANGUAGE plpgsql VOLATILE SECURITY DEFINER
      SET search_path = pg_catalog, pg_temp
      AS $function$
      DECLARE
        table_owner name;
      BEGIN
        SELECT roles.rolname INTO table_owner
          FROM pg_class AS tables
          JOIN pg_roles AS roles ON roles.oid = tables.relowner
         WHERE tables.oid = TG_RELID;
        IF session_user = table_owner OR pg_has_role(session_user, table_owner, 'MEMBER') THEN
          RETURN NEW;
        END IF;

        PERFORM 1
          FROM public.order_commercial_transition_attempts AS attempts
          JOIN public.order_commercial_transition_contexts AS contexts
            ON contexts.id = attempts.context_id
          JOIN public.order_operation_receipts AS receipts
            ON receipts.id = NEW.operation_receipt_id
         WHERE attempts.id = NEW.transition_id
           AND attempts.id = NEW.id
           AND attempts.branch_id = NEW.branch_id
           AND attempts.order_id = NEW.order_id
           AND attempts.order_item_id = NEW.order_item_id
           AND attempts.acceptance_sequence = NEW.acceptance_sequence
           AND attempts.before_price_version_id = NEW.before_price_version_id
           AND attempts.after_price_version_id = NEW.after_price_version_id
           AND attempts.before_evidence_fingerprint = NEW.before_evidence_fingerprint
           AND attempts.after_evidence_fingerprint = NEW.after_evidence_fingerprint
           AND attempts.before_unit_price_amount = NEW.before_unit_price_amount
           AND attempts.after_unit_price_amount = NEW.after_unit_price_amount
           AND attempts.before_publication_decision_reference = NEW.before_publication_decision_reference
           AND attempts.after_publication_decision_reference = NEW.after_publication_decision_reference
           AND attempts.before_quantity = NEW.before_quantity
           AND attempts.after_quantity = NEW.after_quantity
           AND contexts.backend_pid = pg_backend_pid()
           AND contexts.transaction_id = txid_current()
           AND contexts.operation_type = NEW.operation_type
           AND contexts.organization_id = NEW.organization_id
           AND contexts.actor_id = NEW.actor_id
           AND contexts.session_id = NEW.session_id
           AND contexts.correlation_id = NEW.correlation_id
           AND contexts.role_assignment_reference = NEW.role_assignment_reference
           AND contexts.employee_reference IS NOT DISTINCT FROM NEW.employee_reference
           AND contexts.assurance_reference IS NOT DISTINCT FROM NEW.assurance_reference
           AND contexts.request_fingerprint = NEW.request_fingerprint
           AND contexts.audit_event_id IS NULL
           AND receipts.order_id = NEW.order_id
           AND receipts.operation_type = NEW.operation_type
           AND receipts.idempotency_key = NEW.idempotency_key
           AND receipts.actor_id = NEW.actor_id
           AND receipts.xmin::text::bigint = mod(contexts.transaction_id, 4294967296);
        IF NOT FOUND THEN
          RAISE EXCEPTION 'order_repricing_acceptance_transition_mismatch'
            USING ERRCODE = '23514',
              CONSTRAINT = 'order_repricing_acceptance_transition_mismatch';
        END IF;
        RETURN NEW;
      END;
      $function$;

      CREATE TRIGGER order_repricing_acceptances_validate_insert
      BEFORE INSERT ON public.order_repricing_acceptances
      FOR EACH ROW EXECUTE FUNCTION public.validate_order_repricing_acceptance_insert();

      CREATE FUNCTION public.require_order_commercial_transition_completion()
      RETURNS trigger
      LANGUAGE plpgsql VOLATILE SECURITY DEFINER
      SET search_path = pg_catalog, pg_temp
      AS $function$
      BEGIN
        IF NOT EXISTS (
          SELECT 1
            FROM public.order_commercial_transition_contexts AS contexts
            JOIN public.order_repricing_acceptances AS acceptances
              ON acceptances.transition_id = NEW.id
           WHERE contexts.id = NEW.context_id
             AND contexts.completed_at IS NOT NULL
             AND contexts.audit_event_id = acceptances.audit_event_id
        ) THEN
          RAISE EXCEPTION 'Order commercial transition requires receipt, acceptance, and Audit Evidence'
            USING ERRCODE = '42501';
        END IF;
        RETURN NEW;
      END;
      $function$;

      CREATE FUNCTION public.require_order_transition_context_completion()
      RETURNS trigger
      LANGUAGE plpgsql VOLATILE SECURITY DEFINER
      SET search_path = pg_catalog, pg_temp
      AS $function$
      BEGIN
        IF NOT EXISTS (
          SELECT 1
            FROM public.order_commercial_transition_contexts AS contexts
            JOIN public.orders AS orders
              ON orders.id = contexts.order_id
             AND orders.branch_id = contexts.branch_id
           WHERE contexts.id = NEW.id
             AND contexts.completed_at IS NOT NULL
             AND contexts.audit_event_id IS NOT NULL
             AND orders.lock_version = CASE contexts.operation_type
               WHEN 'draft_create' THEN 0
               ELSE contexts.order_version_at_open + 1
             END
        ) THEN
          RAISE EXCEPTION 'Order commercial mutation requires matching receipt, version, and Audit Evidence'
            USING ERRCODE = '42501';
        END IF;
        RETURN NEW;
      END;
      $function$;

      CREATE TRIGGER orders_capture_audit_transition_insert
      BEFORE INSERT ON public.orders
      FOR EACH ROW EXECUTE FUNCTION public.capture_order_audit_transition();

      CREATE TRIGGER orders_capture_audit_transition_update
      BEFORE UPDATE ON public.orders
      FOR EACH ROW EXECUTE FUNCTION public.capture_order_audit_transition();

      CREATE TRIGGER orders_protect_creation_identity
      BEFORE UPDATE OF
        id, branch_id, created_by_actor_id,
        creation_idempotency_key, creation_request_fingerprint
      ON public.orders
      FOR EACH ROW EXECUTE FUNCTION public.protect_order_creation_identity();

      CREATE TRIGGER order_items_capture_commercial_transition
      BEFORE UPDATE OF
        category_id, category_name_snapshot, product_id, product_name_snapshot,
        variant_id, variant_name_snapshot, modifier_snapshot, price_version_id,
        publication_decision_reference, unit_price_amount, quantity, line_total_amount,
        currency_code, menu_revision, quote_evaluated_at, quote_accepted_at,
        quote_evidence_fingerprint
      ON public.order_items
      FOR EACH ROW EXECUTE FUNCTION public.capture_order_commercial_transition();

      CREATE TRIGGER order_items_validate_new_catalog_terms
      BEFORE INSERT ON public.order_items
      FOR EACH ROW EXECUTE FUNCTION public.validate_new_order_item_catalog_terms();

      CREATE TRIGGER order_items_capture_removal
      BEFORE DELETE ON public.order_items
      FOR EACH ROW EXECUTE FUNCTION public.capture_order_item_removal();

      CREATE TRIGGER order_operation_receipts_validate_insert
      BEFORE INSERT ON public.order_operation_receipts
      FOR EACH ROW EXECUTE FUNCTION public.validate_order_operation_receipt_insert();

      CREATE CONSTRAINT TRIGGER order_transition_context_requires_completion
      AFTER INSERT ON public.order_commercial_transition_contexts
      DEFERRABLE INITIALLY DEFERRED
      FOR EACH ROW EXECUTE FUNCTION public.require_order_transition_context_completion();

      CREATE CONSTRAINT TRIGGER order_commercial_transition_requires_completion
      AFTER INSERT ON public.order_commercial_transition_attempts
      DEFERRABLE INITIALLY DEFERRED
      FOR EACH ROW EXECUTE FUNCTION public.require_order_commercial_transition_completion();

      REVOKE ALL ON FUNCTION public.validate_order_repricing_acceptance_insert() FROM PUBLIC;
      REVOKE ALL ON FUNCTION public.require_order_commercial_transition_completion() FROM PUBLIC;
      REVOKE ALL ON FUNCTION public.require_order_transition_context_completion() FROM PUBLIC;
    SQL
  end
end
