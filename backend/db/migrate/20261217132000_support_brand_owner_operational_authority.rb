class SupportBrandOwnerOperationalAuthority < ActiveRecord::Migration[8.1]
  OPERATIONAL_ACTOR_FOREIGN_KEYS = {
    customer_data_access_events: %i[actor_id],
    daily_closing_reports: %i[finalized_by_actor_id prepared_by_actor_id],
    customer_privacy_cases: %i[opened_by_actor_id],
    inventory_recipe_versions: %i[approved_by_actor_id submitted_by_actor_id created_by_actor_id],
    preparation_handoffs: %i[handed_over_by_actor_id ready_by_actor_id],
    cash_movements: %i[actor_id],
    cash_sessions: %i[disposition_actor_id custodian_actor_id closed_by_actor_id],
    customer_profiles: %i[created_by_actor_id updated_by_actor_id],
    preparation_remakes: %i[
      requested_by_actor_id approved_by_actor_id queued_by_actor_id completed_by_actor_id
    ],
    loyalty_adjustment_requests: %i[requested_by_actor_id decided_by_actor_id],
    inventory_waste_events: %i[recorded_by_actor_id],
    inventory_consumptions: %i[actor_id],
    preparation_cancellation_consequences: %i[recorded_by_actor_id],
    preparation_tickets: %i[completed_by_actor_id],
    operations_print_jobs: %i[requested_by_actor_id],
    inventory_suppliers: %i[created_by_actor_id],
    cash_counts: %i[actor_id],
    cash_handovers: %i[incoming_actor_id outgoing_actor_id],
    inventory_audit_events: %i[actor_id],
    cash_movement_authorizations: %i[executed_by_actor_id approved_by_actor_id],
    inventory_goods_receipts: %i[received_by_actor_id],
    customer_service_notes: %i[actor_id],
    cash_discrepancies: %i[disposed_by_actor_id],
    order_loyalty_redemptions: %i[actor_id],
    preparation_items: %i[completed_by_actor_id started_by_actor_id],
    order_table_reference_changes: %i[actor_id],
    customer_consent_events: %i[actor_id],
    inventory_movements: %i[actor_id],
    catalog_branch_availability_events: %i[actor_id],
    operations_print_job_events: %i[actor_id],
    preparation_handoff_events: %i[actor_id],
    inventory_materials: %i[created_by_actor_id],
    inventory_stocktakes: %i[approved_by_actor_id counted_by_actor_id],
    loyalty_ledger_entries: %i[actor_id],
    preparation_execution_receipts: %i[actor_id],
    payment_reconciliation_beneficiary_contexts: %i[recorded_by_actor_id],
    order_cancellation_cases: %i[
      requested_by_actor_id approved_by_actor_id executed_by_actor_id closed_by_actor_id
    ],
    order_operational_case_events: %i[actor_id]
  }.freeze

  OPERATIONAL_ACTOR_BRAND_FOREIGN_KEYS = {
    catalog_price_versions: :created_by_actor_id,
    customer_consent_events: :actor_id,
    customer_data_access_events: :actor_id,
    customer_privacy_cases: :opened_by_actor_id,
    customer_profiles: %i[created_by_actor_id updated_by_actor_id],
    customer_service_notes: :actor_id
  }.freeze

  def up
    execute "SET LOCAL lock_timeout = '5s'"
    execute "SET LOCAL statement_timeout = '30s'"
    create_operational_actor_references!
    replace_operational_actor_foreign_keys!
    install_business_authority_function!
    allow_owner_guarded_runtime_authority!
    allow_owner_catalog_runtime_authority!
  end

  def down
    raise ActiveRecord::IrreversibleMigration,
      "Retained operational actor provenance and Owner authority cannot be discarded"
  end

  private

  def create_operational_actor_references!
    create_table :operational_actor_references, id: false do |table|
      table.uuid :id, null: false, primary_key: true
      table.references :brand, null: false, type: :uuid, foreign_key: { on_delete: :restrict }
      table.string :actor_kind, null: false, limit: 32
      table.uuid :workforce_user_id
      table.uuid :owner_brand_assignment_id
      table.uuid :owner_identity_id
      table.timestamp :created_at, null: false, precision: 6
    end
    add_foreign_key :operational_actor_references, :users,
      column: :workforce_user_id, on_delete: :cascade
    add_foreign_key :operational_actor_references, :owner_brand_assignments,
      column: :owner_brand_assignment_id, on_delete: :restrict
    add_foreign_key :operational_actor_references, :owner_identities,
      column: :owner_identity_id, on_delete: :restrict
    add_index :operational_actor_references, :workforce_user_id,
      unique: true, where: "workforce_user_id IS NOT NULL",
      name: "uq_operational_actor_workforce_user"
    add_index :operational_actor_references, :owner_brand_assignment_id,
      unique: true, where: "owner_brand_assignment_id IS NOT NULL",
      name: "uq_operational_actor_owner_assignment"
    add_index :operational_actor_references, %i[id brand_id], unique: true,
      name: "uq_operational_actor_id_brand"
    add_check_constraint :operational_actor_references, <<~SQL.squish,
      (actor_kind = 'workforce_user'
        AND id = workforce_user_id
        AND workforce_user_id IS NOT NULL
        AND owner_brand_assignment_id IS NULL
        AND owner_identity_id IS NULL)
      OR
      (actor_kind = 'brand_owner'
        AND id = owner_brand_assignment_id
        AND workforce_user_id IS NULL
        AND owner_brand_assignment_id IS NOT NULL
        AND owner_identity_id IS NOT NULL)
    SQL
      name: "operational_actor_references_identity_shape"

    execute <<~SQL
      INSERT INTO operational_actor_references (
        id, brand_id, actor_kind, workforce_user_id, created_at
      )
      SELECT users.id, users.brand_id, 'workforce_user', users.id,
             COALESCE(users.created_at, clock_timestamp())
        FROM users
       WHERE users.brand_id IS NOT NULL;

      INSERT INTO operational_actor_references (
        id, brand_id, actor_kind, owner_brand_assignment_id, owner_identity_id, created_at
      )
      SELECT assignments.id, assignments.brand_id, 'brand_owner', assignments.id,
             assignments.owner_identity_id, COALESCE(assignments.created_at, clock_timestamp())
        FROM owner_brand_assignments AS assignments;

      CREATE FUNCTION public.sync_workforce_operational_actor()
      RETURNS trigger
      LANGUAGE plpgsql SECURITY DEFINER
      SET search_path = pg_catalog, pg_temp
      AS $function$
      BEGIN
        IF NEW.brand_id IS NULL THEN
          RETURN NEW;
        END IF;
        INSERT INTO public.operational_actor_references (
          id, brand_id, actor_kind, workforce_user_id, created_at
        ) VALUES (
          NEW.id, NEW.brand_id, 'workforce_user', NEW.id,
          COALESCE(NEW.created_at, clock_timestamp())
        ) ON CONFLICT (id) DO UPDATE SET brand_id = EXCLUDED.brand_id
          WHERE public.operational_actor_references.actor_kind = 'workforce_user'
            AND public.operational_actor_references.workforce_user_id = EXCLUDED.workforce_user_id;
        RETURN NEW;
      END;
      $function$;

      CREATE FUNCTION public.sync_owner_operational_actor()
      RETURNS trigger
      LANGUAGE plpgsql SECURITY DEFINER
      SET search_path = pg_catalog, pg_temp
      AS $function$
      BEGIN
        INSERT INTO public.operational_actor_references (
          id, brand_id, actor_kind, owner_brand_assignment_id, owner_identity_id, created_at
        ) VALUES (
          NEW.id, NEW.brand_id, 'brand_owner', NEW.id, NEW.owner_identity_id,
          COALESCE(NEW.created_at, clock_timestamp())
        ) ON CONFLICT (id) DO NOTHING;
        RETURN NEW;
      END;
      $function$;

      CREATE TRIGGER users_sync_operational_actor
        AFTER INSERT OR UPDATE OF brand_id ON public.users
        FOR EACH ROW EXECUTE FUNCTION public.sync_workforce_operational_actor();
      CREATE TRIGGER owner_assignments_sync_operational_actor
        AFTER INSERT ON public.owner_brand_assignments
        FOR EACH ROW EXECUTE FUNCTION public.sync_owner_operational_actor();

      REVOKE ALL ON TABLE public.operational_actor_references FROM PUBLIC;
      REVOKE ALL ON FUNCTION public.sync_workforce_operational_actor(),
        public.sync_owner_operational_actor() FROM PUBLIC;
    SQL
  end

  def replace_operational_actor_foreign_keys!
    OPERATIONAL_ACTOR_FOREIGN_KEYS.each do |table, columns|
      columns.each do |column|
        remove_foreign_key table, :users, column: column
        add_foreign_key table, :operational_actor_references,
          column: column, primary_key: :id, on_delete: :restrict
      end
    end

    OPERATIONAL_ACTOR_BRAND_FOREIGN_KEYS.each do |table, columns|
      Array(columns).each do |column|
        foreign_columns = [ column, :brand_id ]
        remove_foreign_key table, :users, column: foreign_columns
        add_foreign_key table, :operational_actor_references,
          column: foreign_columns, primary_key: %i[id brand_id], on_delete: :restrict
      end
    end
  end

  def install_business_authority_function!
    execute <<~SQL
      CREATE FUNCTION public.access_control_business_authority_is_current(
        p_session_secret character varying,
        p_actor_id uuid,
        p_brand_id uuid,
        p_branch_id uuid,
        p_session_id uuid,
        p_capability character varying,
        p_authority_kind character varying,
        p_membership_reference uuid,
        p_authorized_at timestamp with time zone
      ) RETURNS boolean
      LANGUAGE plpgsql VOLATILE SECURITY DEFINER
      SET search_path TO 'pg_catalog', 'pg_temp'
      AS $function$
      DECLARE
        v_now timestamptz := clock_timestamp();
        v_authorized boolean;
      BEGIN
        IF p_authority_kind = 'permission_profile' THEN
          RETURN public.access_control_permission_profile_authority_is_current(
            p_session_secret, p_actor_id, p_brand_id, p_branch_id,
            p_session_id, p_capability, p_membership_reference, p_authorized_at
          );
        END IF;
        IF p_authority_kind <> 'brand_ownership'
           OR p_session_secret IS NULL
           OR p_actor_id IS DISTINCT FROM p_membership_reference
           OR p_authorized_at > v_now + interval '5 seconds'
           OR p_authorized_at < v_now - interval '5 minutes' THEN
          RETURN false;
        END IF;

        SELECT true INTO v_authorized
          FROM public.owner_authentication_sessions AS sessions
          JOIN public.owner_brand_assignments AS assignments
            ON assignments.id = sessions.owner_brand_assignment_id
           AND assignments.id = p_membership_reference
           AND assignments.owner_identity_id = sessions.owner_identity_id
           AND assignments.brand_id = sessions.brand_id
          JOIN public.owner_identities AS owners
            ON owners.id = sessions.owner_identity_id
           AND owners.security_version = sessions.security_version
          JOIN public.brands AS brands ON brands.id = sessions.brand_id
          JOIN public.branches AS branches
            ON branches.id = sessions.selected_branch_id
           AND branches.brand_id = sessions.brand_id
         WHERE sessions.id = p_session_id
           AND sessions.brand_id = p_brand_id
           AND sessions.selected_branch_id = p_branch_id
           AND sessions.secret_verifier_digest = encode(
             sha256(convert_to(p_session_secret, 'UTF8')), 'hex'
           )
           AND sessions.revoked_at IS NULL
           AND v_now < sessions.idle_expires_at
           AND v_now < sessions.absolute_expires_at
           AND owners.status = 'active'
           AND assignments.status = 'active'
           AND brands.platform_status = 'active'
           AND branches.platform_status = 'active'
         FOR SHARE OF sessions, assignments, owners, brands, branches;
        RETURN COALESCE(v_authorized, false);
      END;
      $function$;

      REVOKE ALL ON FUNCTION public.access_control_business_authority_is_current(
        character varying, uuid, uuid, uuid, uuid, character varying,
        character varying, uuid, timestamp with time zone
      ) FROM PUBLIC;
    SQL
  end

  def allow_owner_order_commercial_authority!
    remove_check_constraint :order_commercial_transition_contexts,
      name: "order_commercial_transition_contexts_authority_valid"
    add_check_constraint :order_commercial_transition_contexts,
      "authority_kind IN ('permission_profile', 'brand_ownership')",
      name: "order_commercial_transition_contexts_authority_valid"

    execute <<~SQL
      CREATE OR REPLACE FUNCTION public.order_open_commercial_transition(
        p_operation_type character varying, p_session_secret character varying,
        p_brand_id uuid, p_branch_id uuid, p_order_id uuid, p_order_item_id uuid,
        p_actor_id uuid, p_session_id uuid, p_correlation_id uuid,
        p_capability character varying, p_authority_kind character varying,
        p_membership_reference uuid, p_employee_reference uuid,
        p_assurance_reference uuid, p_authorized_at timestamp with time zone,
        p_idempotency_key character varying, p_request_fingerprint character varying
      ) RETURNS uuid
      LANGUAGE plpgsql SECURITY DEFINER
      SET search_path TO 'pg_catalog', 'pg_temp'
      AS $function$
      DECLARE
        context_id uuid := gen_random_uuid();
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
          OR p_authority_kind NOT IN ('permission_profile', 'brand_ownership')
          OR p_employee_reference IS NOT NULL
          OR p_assurance_reference IS DISTINCT FROM p_membership_reference
          OR NOT public.access_control_business_authority_is_current(
            p_session_secret, p_actor_id, p_brand_id, p_branch_id,
            p_session_id, p_capability, p_authority_kind,
            p_membership_reference, p_authorized_at
          ) THEN
          RAISE EXCEPTION 'Order commercial operation is not approved' USING ERRCODE = '42501';
        END IF;

        PERFORM 1 FROM public.branches AS branches
        JOIN public.brands AS brands ON brands.id = branches.brand_id
        WHERE branches.id = p_branch_id AND brands.id = p_brand_id;
        IF NOT FOUND THEN
          RAISE EXCEPTION 'Order transition Branch scope is invalid' USING ERRCODE = '42501';
        END IF;

        IF p_operation_type = 'draft_create' THEN
          IF p_order_item_id IS NOT NULL OR EXISTS (
            SELECT 1 FROM public.orders WHERE id = p_order_id
          ) OR EXISTS (
            SELECT 1 FROM public.orders
            WHERE branch_id = p_branch_id AND creation_idempotency_key = p_idempotency_key
          ) THEN
            RAISE EXCEPTION 'Draft creation transition scope is invalid' USING ERRCODE = '42501';
          END IF;
        ELSE
          SELECT orders.lock_version INTO opening_order_version
          FROM public.orders AS orders
          WHERE orders.id = p_order_id AND orders.branch_id = p_branch_id
            AND orders.status = 'draft' AND orders.commercial_schema_version = 2
          FOR UPDATE;
          IF NOT FOUND THEN
            RAISE EXCEPTION 'Order transition scope is invalid' USING ERRCODE = '42501';
          END IF;
          IF p_operation_type IN ('item_update', 'item_remove') THEN
            IF p_order_item_id IS NULL THEN
              RAISE EXCEPTION 'Order transition Item identity is required' USING ERRCODE = '42501';
            END IF;
            PERFORM 1 FROM public.order_items AS items
            WHERE items.id = p_order_item_id AND items.order_id = p_order_id FOR UPDATE;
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
          brand_id, branch_id, order_id, order_item_id, actor_id, session_id,
          correlation_id, membership_reference, employee_reference, assurance_reference,
          idempotency_key, request_fingerprint, authorized_at, opened_at, authorization_locked,
          order_version_at_open
        ) VALUES (
          context_id, pg_backend_pid(), txid_current(), p_operation_type, p_capability,
          p_authority_kind, p_brand_id, p_branch_id, p_order_id, p_order_item_id,
          p_actor_id, p_session_id, p_correlation_id, p_membership_reference,
          p_employee_reference, p_assurance_reference, p_idempotency_key,
          p_request_fingerprint, p_authorized_at, statement_timestamp(), true,
          opening_order_version
        );
        RETURN context_id;
      EXCEPTION WHEN no_data_found OR too_many_rows THEN
        RAISE EXCEPTION 'One exact Order authorization context is required'
          USING ERRCODE = '42501';
      END;
      $function$;
    SQL
  end

  def allow_owner_guarded_runtime_authority!
    replace_boolean_authority_function!(
      :payment_financial_authority_is_current,
      %w[
        pos.payments.cash.confirm
        pos.payments.evidence.submit
        pos.payments.bank.observe
        pos.payments.reconciliation.approve
      ]
    )
    replace_boolean_authority_function!(
      :payment_refund_authority_is_current,
      %w[
        pos.payments.refund.request
        pos.payments.refund.approve
        pos.payments.refund.execute
      ]
    )
    replace_boolean_authority_function!(
      :payment_review_authority_is_current,
      %w[pos.payments.review.read]
    )
    replace_boolean_authority_function!(
      :reporting_daily_close_authority_is_current,
      %w[
        pos.reporting.daily_close.read
        pos.reporting.daily_close.prepare
        pos.reporting.daily_close.finalize
      ]
    )
    allow_owner_order_commercial_authority!
    allow_owner_preparation_execution_authority!
    allow_owner_guarded_runtime_constraints!
    allow_owner_cash_refund_recovery_authority!
  end

  def allow_owner_catalog_runtime_authority!
    add_column :catalog_runtime_mutation_contexts, :authority_kind, :string,
      limit: 32, null: false, default: "permission_profile"
    change_column_default :catalog_runtime_mutation_contexts, :authority_kind, from: "permission_profile", to: nil
    add_check_constraint :catalog_runtime_mutation_contexts,
      "authority_kind IN ('permission_profile', 'brand_ownership')",
      name: "catalog_runtime_mutation_contexts_authority_kind_valid"

    execute <<~SQL
      DROP FUNCTION public.catalog_open_runtime_mutation(
        character varying, character varying, uuid, uuid, uuid, uuid, uuid, uuid,
        uuid, uuid, character varying, timestamp with time zone
      );

      CREATE FUNCTION public.catalog_open_runtime_mutation(
        p_operation character varying,
        p_session_secret character varying,
        p_brand_id uuid,
        p_branch_id uuid,
        p_actor_id uuid,
        p_session_id uuid,
        p_correlation_id uuid,
        p_assurance_reference uuid,
        p_membership_reference uuid,
        p_authority_kind character varying,
        p_target_id uuid,
        p_replay_key character varying,
        p_authorized_at timestamp with time zone
      ) RETURNS uuid
      LANGUAGE plpgsql SECURITY DEFINER
      SET search_path TO 'pg_catalog', 'pg_temp'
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
        IF p_branch_id IS NULL
          OR p_authority_kind NOT IN ('permission_profile', 'brand_ownership')
          OR p_assurance_reference IS DISTINCT FROM p_membership_reference THEN
          RAISE EXCEPTION 'One selected Branch authority is required for Catalog mutation'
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

        IF NOT public.access_control_business_authority_is_current(
          p_session_secret, p_actor_id, p_brand_id, p_branch_id,
          p_session_id, required_capability, p_authority_kind,
          p_membership_reference, p_authorized_at
        ) THEN
          RAISE EXCEPTION 'Current Catalog authority is required for mutation'
            USING ERRCODE = '42501';
        END IF;

        INSERT INTO public.catalog_runtime_mutation_contexts (
          id, backend_pid, transaction_id, operation, capability, authority_kind,
          brand_id, branch_id, actor_id, session_id,
          correlation_id, assurance_reference, membership_reference,
          target_id, replay_key, opened_at, authorized_at
        ) VALUES (
          context_id, pg_backend_pid(), txid_current(), p_operation, required_capability,
          p_authority_kind, p_brand_id, p_branch_id, p_actor_id, p_session_id,
          p_correlation_id, p_assurance_reference, p_membership_reference,
          p_target_id, p_replay_key, statement_timestamp(), p_authorized_at
        );
        RETURN context_id;
      END;
      $function$;

      REVOKE ALL ON FUNCTION public.catalog_open_runtime_mutation(
        character varying, character varying, uuid, uuid, uuid, uuid, uuid, uuid,
        uuid, character varying, uuid, character varying, timestamp with time zone
      ) FROM PUBLIC;

      CREATE OR REPLACE FUNCTION public.catalog_lock_runtime_authorization(p_context_id uuid)
      RETURNS void
      LANGUAGE plpgsql SECURITY DEFINER
      SET search_path TO 'pg_catalog', 'pg_temp'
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

        IF context_record.authority_kind = 'permission_profile' THEN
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
            AND sessions.workforce_branch_membership_id = context_record.membership_reference
            AND sessions.revoked_at IS NULL
            AND statement_timestamp() < sessions.idle_expires_at
            AND statement_timestamp() < sessions.absolute_expires_at
            AND users.status = 'active'
            AND memberships.id = context_record.membership_reference
            AND memberships.brand_id = context_record.brand_id
            AND memberships.branch_id = context_record.branch_id
            AND memberships.status = 'active'
            AND branches.platform_status = 'active'
            AND revisions.status IN ('published', 'superseded')
            AND profiles.status = 'active'
          FOR SHARE OF sessions, users, memberships, branches, revisions, profiles, grants;
        ELSIF context_record.authority_kind = 'brand_ownership' THEN
          PERFORM 1
          FROM public.owner_authentication_sessions AS sessions
          JOIN public.owner_brand_assignments AS assignments
            ON assignments.id = sessions.owner_brand_assignment_id
           AND assignments.owner_identity_id = sessions.owner_identity_id
           AND assignments.brand_id = sessions.brand_id
          JOIN public.owner_identities AS owners
            ON owners.id = sessions.owner_identity_id
           AND owners.security_version = sessions.security_version
          JOIN public.brands AS brands ON brands.id = sessions.brand_id
          JOIN public.branches AS branches
            ON branches.id = sessions.selected_branch_id
           AND branches.brand_id = sessions.brand_id
          WHERE sessions.id = context_record.session_id
            AND sessions.owner_brand_assignment_id = context_record.actor_id
            AND sessions.brand_id = context_record.brand_id
            AND sessions.selected_branch_id = context_record.branch_id
            AND assignments.id = context_record.membership_reference
            AND sessions.revoked_at IS NULL
            AND statement_timestamp() < sessions.idle_expires_at
            AND statement_timestamp() < sessions.absolute_expires_at
            AND owners.status = 'active'
            AND assignments.status = 'active'
            AND brands.platform_status = 'active'
            AND branches.platform_status = 'active'
          FOR SHARE OF sessions, assignments, owners, brands, branches;
        ELSE
          RAISE EXCEPTION 'Catalog authority kind is invalid' USING ERRCODE = '42501';
        END IF;

        IF NOT FOUND THEN
          RAISE EXCEPTION 'Live locked Catalog authority is required'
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

  def replace_boolean_authority_function!(name, capabilities)
    quoted_capabilities = capabilities.map { |value| connection.quote(value) }.join(", ")
    execute <<~SQL
      CREATE OR REPLACE FUNCTION public.#{name}(
        p_session_secret character varying,
        p_actor_id uuid,
        p_brand_id uuid,
        p_branch_id uuid,
        p_session_id uuid,
        p_correlation_id uuid,
        p_capability character varying,
        p_authority_kind character varying,
        p_membership_reference uuid,
        p_employee_reference uuid,
        p_assurance_reference uuid,
        p_authorized_at timestamp with time zone
      ) RETURNS boolean
      LANGUAGE sql STABLE SECURITY DEFINER
      SET search_path TO 'pg_catalog', 'pg_temp'
      AS $function$
        SELECT p_correlation_id IS NOT NULL
          AND p_capability IN (#{quoted_capabilities})
          AND p_authority_kind IN ('permission_profile', 'brand_ownership')
          AND p_employee_reference IS NULL
          AND p_assurance_reference = p_membership_reference
          AND public.access_control_business_authority_is_current(
            p_session_secret,
            p_actor_id,
            p_brand_id,
            p_branch_id,
            p_session_id,
            p_capability,
            p_authority_kind,
            p_membership_reference,
            p_authorized_at
          );
      $function$;
    SQL
  end

  def allow_owner_preparation_execution_authority!
    execute <<~SQL
      CREATE OR REPLACE FUNCTION public.preparation_open_execution_transition(
        p_operation_type character varying, p_session_secret character varying,
        p_brand_id uuid, p_branch_id uuid, p_ticket_id uuid, p_item_id uuid,
        p_actor_id uuid, p_session_id uuid, p_correlation_id uuid,
        p_capability character varying, p_authority_kind character varying,
        p_membership_reference uuid, p_employee_reference uuid,
        p_assurance_reference uuid, p_authorized_at timestamp with time zone,
        p_idempotency_key character varying, p_request_fingerprint character varying,
        p_before_state jsonb
      ) RETURNS uuid
      LANGUAGE plpgsql SECURITY DEFINER
      SET search_path TO 'pg_catalog', 'pg_temp'
      AS $function$
      DECLARE
        v_context_id uuid := public.gen_random_uuid();
      BEGIN
        IF p_operation_type NOT IN ('item_start', 'item_complete', 'ticket_complete')
          OR p_capability <> 'pos.preparation.work.execute'
          OR p_authority_kind NOT IN ('permission_profile', 'brand_ownership')
          OR p_employee_reference IS NOT NULL
          OR p_assurance_reference IS DISTINCT FROM p_membership_reference
          OR (p_operation_type = 'ticket_complete') IS DISTINCT FROM (p_item_id IS NULL)
          OR p_request_fingerprint !~ '^[0-9a-f]{64}$'
          OR jsonb_typeof(p_before_state) <> 'object'
          OR char_length(p_idempotency_key) NOT BETWEEN 16 AND 200
          OR NOT public.access_control_business_authority_is_current(
            p_session_secret, p_actor_id, p_brand_id, p_branch_id,
            p_session_id, p_capability, p_authority_kind,
            p_membership_reference, p_authorized_at
          ) THEN
          RAISE EXCEPTION 'Preparation execution operation is not approved'
            USING ERRCODE = '42501';
        END IF;

        PERFORM 1 FROM public.preparation_tickets AS tickets
        WHERE tickets.id = p_ticket_id AND tickets.brand_id = p_brand_id
          AND tickets.branch_id = p_branch_id FOR UPDATE;
        IF NOT FOUND THEN
          RAISE EXCEPTION 'Preparation execution Ticket scope is invalid' USING ERRCODE = '42501';
        END IF;
        IF p_item_id IS NOT NULL THEN
          PERFORM 1 FROM public.preparation_items AS items
          WHERE items.id = p_item_id AND items.preparation_ticket_id = p_ticket_id FOR UPDATE;
          IF NOT FOUND THEN
            RAISE EXCEPTION 'Preparation execution Item scope is invalid' USING ERRCODE = '42501';
          END IF;
        END IF;

        INSERT INTO public.preparation_transition_contexts (
          id, backend_pid, transaction_id, context_kind, operation_type,
          brand_id, branch_id, preparation_ticket_id, preparation_item_id,
          actor_id, session_id, correlation_id, capability, authority_kind,
          membership_reference, employee_reference, assurance_reference,
          idempotency_key, request_fingerprint, before_state, opened_at
        ) VALUES (
          v_context_id, pg_backend_pid(), txid_current(), 'execution', p_operation_type,
          p_brand_id, p_branch_id, p_ticket_id, p_item_id, p_actor_id, p_session_id,
          p_correlation_id, p_capability, p_authority_kind, p_membership_reference,
          p_employee_reference, p_assurance_reference, p_idempotency_key,
          p_request_fingerprint, p_before_state, statement_timestamp()
        );
        RETURN v_context_id;
      EXCEPTION WHEN no_data_found OR too_many_rows THEN
        RAISE EXCEPTION 'One exact Preparation execution authorization is required'
          USING ERRCODE = '42501';
      END;
      $function$;
    SQL
  end

  def allow_owner_guarded_runtime_constraints!
    remove_check_constraint :order_repricing_acceptances,
      name: "order_repricing_acceptances_authority_valid"
    add_check_constraint :order_repricing_acceptances,
      "capability = 'pos.orders.update' AND authority_kind IN ('permission_profile', 'brand_ownership')",
      name: "order_repricing_acceptances_authority_valid"

    remove_check_constraint :payment_refund_approvals,
      name: "payment_refund_approvals_elevated_authority"
    add_check_constraint :payment_refund_approvals,
      "authority_kind IN ('permission_profile', 'brand_ownership')",
      name: "payment_refund_approvals_elevated_authority"

    remove_check_constraint :payment_settlement_transition_contexts,
      name: "payment_settlement_transition_authority_valid"
    add_check_constraint :payment_settlement_transition_contexts, <<~SQL.squish,
      authority_kind IN ('permission_profile', 'brand_ownership')
      AND expected_attempt_status IN ('succeeded', 'failed')
      AND producer = 'payments.confirm_settlement'
      AND (
        (payment_method = 'cash' AND capability = 'pos.payments.cash.confirm'
          AND reconciliation_case_id IS NULL)
        OR
        (payment_method = 'bank_transfer'
          AND capability = 'pos.payments.reconciliation.approve'
          AND reconciliation_case_id IS NOT NULL
          AND expected_attempt_status = 'succeeded')
      )
    SQL
      name: "payment_settlement_transition_authority_valid"

    execute <<~SQL
      ALTER TABLE public.preparation_transition_contexts
        DROP CONSTRAINT preparation_transition_contexts_shape;
      ALTER TABLE public.preparation_transition_contexts
        ADD CONSTRAINT preparation_transition_contexts_shape CHECK (
          (context_kind = 'intake'
            AND operation_type = 'dispatch_accept'
            AND outbox_event_id IS NOT NULL
            AND preparation_dispatch_id IS NOT NULL
            AND dispatch_attempt_id IS NOT NULL
            AND lease_token IS NOT NULL
            AND actor_id IS NULL
            AND session_id IS NULL
            AND capability IS NULL
            AND idempotency_key IS NULL
            AND request_fingerprint IS NULL
            AND before_state IS NULL)
          OR
          (context_kind = 'execution'
            AND operation_type IN ('item_start', 'item_complete', 'ticket_complete')
            AND brand_id IS NOT NULL
            AND branch_id IS NOT NULL
            AND preparation_ticket_id IS NOT NULL
            AND actor_id IS NOT NULL
            AND session_id IS NOT NULL
            AND correlation_id IS NOT NULL
            AND capability = 'pos.preparation.work.execute'
            AND authority_kind IN ('permission_profile', 'brand_ownership')
            AND membership_reference IS NOT NULL
            AND idempotency_key IS NOT NULL
            AND request_fingerprint ~ '^[0-9a-f]{64}$'
            AND jsonb_typeof(before_state) = 'object'
            AND ((operation_type = 'ticket_complete' AND preparation_item_id IS NULL)
              OR (operation_type IN ('item_start', 'item_complete')
                AND preparation_item_id IS NOT NULL)))
        );
    SQL
  end

  def allow_owner_cash_refund_recovery_authority!
    execute <<~SQL
      CREATE OR REPLACE FUNCTION public.enforce_cash_refund_custody()
      RETURNS trigger
      LANGUAGE plpgsql
      SET search_path TO 'pg_catalog', 'pg_temp'
      AS $function$
      BEGIN
        IF NEW.movement_type = 'cash_refund'
          AND NOT EXISTS (
            SELECT 1 FROM public.cash_sessions AS sessions
            WHERE sessions.id = NEW.cash_session_id
              AND sessions.status = 'open'
              AND sessions.custodian_actor_id = NEW.actor_id
          )
          AND NOT EXISTS (
            SELECT 1 FROM public.payment_refund_execution_attempts AS attempts
            WHERE attempts.id = NEW.source_id
              AND NEW.source_type = 'refund_execution'
              AND attempts.actor_id = NEW.actor_id
              AND attempts.authority_kind IN ('permission_profile', 'brand_ownership')
          ) THEN
          RAISE EXCEPTION 'Cash Refund executor needs custody or an explicit recovery grant'
            USING ERRCODE = '23514';
        END IF;
        RETURN NEW;
      END;
      $function$;
    SQL
  end
end
