class CreateStageCFrontlineServiceOperations < ActiveRecord::Migration[8.1]
  def up
    execute "SET LOCAL lock_timeout = '5s'"
    execute "SET LOCAL statement_timeout = '30s'"

    add_order_table_references!
    add_branch_availability_history!
    extend_catalog_runtime_boundary!
    create_handoff_evidence!
    create_print_evidence!
    protect_append_only_history!
  end

  def down
    raise ActiveRecord::IrreversibleMigration,
      "Stage C service, availability and print evidence must be retained"
  end

  private

  def add_order_table_references!
    add_column :orders, :table_reference, :string, limit: 32
    add_check_constraint :orders,
      "table_reference IS NULL OR (channel = 'dine_in' AND " \
        "length(btrim(table_reference)) BETWEEN 1 AND 32)",
      name: "orders_table_reference_shape"

    add_column :preparation_tickets, :service_channel, :string, limit: 16
    add_column :preparation_tickets, :table_reference_snapshot, :string, limit: 32
    execute <<~SQL
      UPDATE preparation_tickets AS tickets
         SET service_channel = orders.channel,
             table_reference_snapshot = orders.table_reference
        FROM orders
       WHERE orders.id = tickets.order_id
    SQL
    change_column_null :preparation_tickets, :service_channel, false
    add_check_constraint :preparation_tickets,
      "service_channel IN ('dine_in', 'takeaway') AND " \
        "(table_reference_snapshot IS NULL OR (service_channel = 'dine_in' AND " \
        "length(btrim(table_reference_snapshot)) BETWEEN 1 AND 32))",
      name: "preparation_tickets_service_location_shape"

    create_table :order_table_reference_changes, id: :uuid do |table|
      table.references :organization, null: false, type: :uuid, foreign_key: { on_delete: :restrict }
      table.references :branch, null: false, type: :uuid, foreign_key: { on_delete: :restrict }
      table.references :order, null: false, type: :uuid, foreign_key: { on_delete: :restrict }
      table.string :previous_reference, limit: 32
      table.string :new_reference, limit: 32
      table.string :reason, limit: 500
      table.uuid :actor_id, null: false
      table.string :idempotency_key, null: false, limit: 200
      table.timestamp :occurred_at, null: false, precision: 6
      table.timestamp :created_at, null: false, precision: 6
    end
    add_foreign_key :order_table_reference_changes, :users, column: :actor_id, on_delete: :restrict
    add_index :order_table_reference_changes, [ :branch_id, :idempotency_key ],
      unique: true, name: "uq_order_table_reference_change_request"
    add_check_constraint :order_table_reference_changes,
      "previous_reference IS DISTINCT FROM new_reference AND " \
        "(previous_reference IS NULL OR length(btrim(previous_reference)) BETWEEN 1 AND 32) AND " \
        "(new_reference IS NULL OR length(btrim(new_reference)) BETWEEN 1 AND 32) AND " \
        "((previous_reference IS NULL AND reason IS NULL) OR " \
        "(reason IS NOT NULL AND length(btrim(reason)) BETWEEN 1 AND 500))",
      name: "order_table_reference_changes_shape"
  end

  def add_branch_availability_history!
    create_table :catalog_branch_availability_events, id: :uuid do |table|
      table.references :organization, null: false, type: :uuid, foreign_key: { on_delete: :restrict }
      table.references :branch, null: false, type: :uuid, foreign_key: { on_delete: :restrict }
      table.references :catalog_branch_assortment, null: false, type: :uuid,
        foreign_key: { on_delete: :restrict }, index: false
      table.references :catalog_variant, null: false, type: :uuid,
        foreign_key: { to_table: :product_variants, on_delete: :restrict }, index: false
      table.boolean :previous_available, null: false
      table.boolean :available, null: false
      table.string :reason, limit: 500
      table.timestamp :expected_restored_at, precision: 6
      table.uuid :actor_id, null: false
      table.string :idempotency_key, null: false, limit: 200
      table.timestamp :occurred_at, null: false, precision: 6
      table.timestamp :created_at, null: false, precision: 6
    end
    add_foreign_key :catalog_branch_availability_events, :users,
      column: :actor_id, on_delete: :restrict
    add_index :catalog_branch_availability_events, [ :branch_id, :idempotency_key ],
      unique: true, name: "uq_catalog_branch_availability_event_request"
    add_index :catalog_branch_availability_events,
      [ :branch_id, :catalog_variant_id, :occurred_at ],
      name: "ix_catalog_branch_availability_events_variant"
    add_check_constraint :catalog_branch_availability_events,
      "previous_available IS DISTINCT FROM available AND " \
        "(available OR (reason IS NOT NULL AND length(btrim(reason)) BETWEEN 1 AND 500)) AND " \
        "(available = FALSE OR expected_restored_at IS NULL)",
      name: "catalog_branch_availability_events_shape"
  end

  def create_handoff_evidence!
    create_table :preparation_handoffs, id: :uuid do |table|
      table.references :organization, null: false, type: :uuid, foreign_key: { on_delete: :restrict }
      table.references :branch, null: false, type: :uuid, foreign_key: { on_delete: :restrict }
      table.references :order, null: false, type: :uuid, foreign_key: { on_delete: :restrict }
      table.references :preparation_ticket, null: false, type: :uuid,
        foreign_key: { on_delete: :restrict }
      table.string :status, null: false, limit: 24
      table.uuid :ready_by_actor_id, null: false
      table.timestamp :ready_at, null: false, precision: 6
      table.uuid :handed_over_by_actor_id
      table.timestamp :handed_over_at, precision: 6
      table.string :linkage_basis, limit: 32
      table.string :confirmation_method, limit: 32
      table.string :ready_idempotency_key, null: false, limit: 200
      table.string :handoff_idempotency_key, limit: 200
      table.integer :lock_version, null: false, default: 0
      table.timestamps null: false
    end
    add_foreign_key :preparation_handoffs, :users,
      column: :ready_by_actor_id, on_delete: :restrict
    add_foreign_key :preparation_handoffs, :users,
      column: :handed_over_by_actor_id, on_delete: :restrict
    add_index :preparation_handoffs, :preparation_ticket_id,
      unique: true, name: "uq_preparation_handoffs_ticket"
    add_index :preparation_handoffs, [ :branch_id, :ready_idempotency_key ],
      unique: true, name: "uq_preparation_handoffs_ready_request"
    add_index :preparation_handoffs, [ :branch_id, :handoff_idempotency_key ],
      unique: true, where: "handoff_idempotency_key IS NOT NULL",
      name: "uq_preparation_handoffs_handoff_request"
    add_check_constraint :preparation_handoffs,
      <<~SQL.squish,
        (status = 'ready' AND handed_over_by_actor_id IS NULL AND handed_over_at IS NULL
          AND linkage_basis IS NULL AND confirmation_method IS NULL
          AND handoff_idempotency_key IS NULL AND lock_version = 0)
        OR
        (status = 'handed_over' AND handed_over_by_actor_id IS NOT NULL
          AND handed_over_at IS NOT NULL AND handoff_idempotency_key IS NOT NULL
          AND lock_version = 1 AND
          ((linkage_basis = 'order_reference' AND confirmation_method = 'verbal_order_match')
            OR (linkage_basis = 'table_reference' AND confirmation_method = 'table_presence')))
      SQL
      name: "preparation_handoffs_lifecycle_shape"

    create_table :preparation_handoff_events, id: :uuid do |table|
      table.references :organization, null: false, type: :uuid, foreign_key: { on_delete: :restrict }
      table.references :branch, null: false, type: :uuid, foreign_key: { on_delete: :restrict }
      table.references :preparation_handoff, null: false, type: :uuid,
        foreign_key: { on_delete: :restrict }, index: false
      table.string :event_type, null: false, limit: 32
      table.uuid :actor_id, null: false
      table.string :idempotency_key, null: false, limit: 200
      table.string :reason, limit: 500
      table.jsonb :metadata, null: false, default: {}
      table.timestamp :occurred_at, null: false, precision: 6
      table.timestamp :created_at, null: false, precision: 6
    end
    add_foreign_key :preparation_handoff_events, :users, column: :actor_id, on_delete: :restrict
    add_index :preparation_handoff_events,
      [ :branch_id, :event_type, :idempotency_key ],
      unique: true, name: "uq_preparation_handoff_events_request"
    add_check_constraint :preparation_handoff_events,
      "event_type IN ('ready_confirmed', 'handed_over', 'issue_reported') AND " \
        "(event_type <> 'issue_reported' OR " \
        "(reason IS NOT NULL AND length(btrim(reason)) BETWEEN 1 AND 500))",
      name: "preparation_handoff_events_shape"
  end

  def extend_catalog_runtime_boundary!
    execute <<~'SQL'
      DO $migration$
      DECLARE
        definition text;
        old_fragment text;
        new_fragment text;
      BEGIN
        definition := pg_get_functiondef(
          'public.catalog_open_runtime_mutation(varchar,varchar,uuid,uuid,uuid,uuid,uuid,uuid,uuid,uuid,uuid,varchar)'::regprocedure
        );
        old_fragment := $old$    WHEN 'assortment_upsert' THEN 'catalog.branch_assortment.manage'
          WHEN 'menu_publish' THEN 'catalog.branch_menu.publish'$old$;
        new_fragment := $new$    WHEN 'assortment_upsert' THEN 'catalog.branch_assortment.manage'
          WHEN 'availability_transition' THEN 'pos.catalog.availability.manage'
          WHEN 'menu_publish' THEN 'catalog.branch_menu.publish'$new$;
        IF position(old_fragment IN definition) = 0 THEN
          RAISE EXCEPTION 'Catalog runtime operation registry shape is unexpected';
        END IF;
        definition := replace(definition, old_fragment, new_fragment);

        old_fragment := $old$      AND role_code = 'owner'
            AND brand_id IS NULL
            AND branch_id IS NULL$old$;
        new_fragment := $new$      AND (
              (p_operation = 'availability_transition' AND (
                (role_code = 'owner' AND brand_id IS NULL AND branch_id IS NULL)
                OR (role_code = 'branch_manager' AND brand_id = p_brand_id AND branch_id = p_branch_id)
              ))
              OR (p_operation <> 'availability_transition'
                AND role_code = 'owner' AND brand_id IS NULL AND branch_id IS NULL)
            )$new$;
        IF position(old_fragment IN definition) = 0 THEN
          RAISE EXCEPTION 'Catalog runtime role authority shape is unexpected';
        END IF;
        definition := replace(definition, old_fragment, new_fragment);

        old_fragment := $old$      AND branch_id IS NULL
            AND action_code = required_capability$old$;
        new_fragment := $new$      AND (
              (p_operation = 'availability_transition' AND (branch_id IS NULL OR branch_id = p_branch_id))
              OR (p_operation <> 'availability_transition' AND branch_id IS NULL)
            )
            AND action_code = required_capability$new$;
        IF position(old_fragment IN definition) = 0 THEN
          RAISE EXCEPTION 'Catalog runtime MFA scope shape is unexpected';
        END IF;
        EXECUTE replace(definition, old_fragment, new_fragment);

        definition := pg_get_functiondef(
          'public.catalog_guard_runtime_mutation()'::regprocedure
        );
        old_fragment := $old$    WHEN 'menu_publish' THEN$old$;
        new_fragment := $new$    WHEN 'availability_transition' THEN
          allowed_keys := ARRAY['available', 'lock_version', 'updated_at'];
          IF TG_TABLE_NAME <> 'catalog_branch_assortments' OR TG_OP <> 'UPDATE'
            OR NOT changed_keys <@ allowed_keys THEN
            RAISE EXCEPTION 'Invalid Branch availability boundary' USING ERRCODE = '42501';
          END IF;
          target_type := 'catalog.branch_assortment';
        WHEN 'menu_publish' THEN$new$;
        IF position(old_fragment IN definition) = 0 THEN
          RAISE EXCEPTION 'Catalog mutation guard shape is unexpected';
        END IF;
        EXECUTE replace(definition, old_fragment, new_fragment);

        definition := pg_get_functiondef(
          'public.catalog_lock_runtime_authorization(uuid)'::regprocedure
        );
        old_fragment := $old$    AND roles.role_code = 'owner'
          AND roles.brand_id IS NULL
          AND roles.branch_id IS NULL$old$;
        new_fragment := $new$    AND (
          (context_record.operation = 'availability_transition' AND (
            (roles.role_code = 'owner' AND roles.brand_id IS NULL AND roles.branch_id IS NULL)
            OR (roles.role_code = 'branch_manager'
              AND roles.brand_id = context_record.brand_id
              AND roles.branch_id = context_record.branch_id)
          ))
          OR (context_record.operation <> 'availability_transition'
            AND roles.role_code = 'owner' AND roles.brand_id IS NULL AND roles.branch_id IS NULL)
        )$new$;
        IF position(old_fragment IN definition) = 0 THEN
          RAISE EXCEPTION 'Catalog locked role authority shape is unexpected';
        END IF;
        definition := replace(definition, old_fragment, new_fragment);
        old_fragment := $old$    AND assurances.branch_id IS NULL
          AND assurances.action_code = context_record.capability$old$;
        new_fragment := $new$    AND (
          (context_record.operation = 'availability_transition'
            AND (assurances.branch_id IS NULL OR assurances.branch_id = context_record.branch_id))
          OR (context_record.operation <> 'availability_transition' AND assurances.branch_id IS NULL)
        )
          AND assurances.action_code = context_record.capability$new$;
        IF position(old_fragment IN definition) = 0 THEN
          RAISE EXCEPTION 'Catalog locked MFA authority shape is unexpected';
        END IF;
        EXECUTE replace(definition, old_fragment, new_fragment);

        definition := pg_get_functiondef(
          'public.catalog_runtime_authorization_is_current(uuid)'::regprocedure
        );
        old_fragment := $old$      AND roles.role_code = 'owner'
            AND roles.brand_id IS NULL
            AND roles.branch_id IS NULL$old$;
        new_fragment := $new$      AND (
              (contexts.operation = 'availability_transition' AND (
                (roles.role_code = 'owner' AND roles.brand_id IS NULL AND roles.branch_id IS NULL)
                OR (roles.role_code = 'branch_manager'
                  AND roles.brand_id = contexts.brand_id AND roles.branch_id = contexts.branch_id)
              ))
              OR (contexts.operation <> 'availability_transition'
                AND roles.role_code = 'owner' AND roles.brand_id IS NULL AND roles.branch_id IS NULL)
            )$new$;
        IF position(old_fragment IN definition) = 0 THEN
          RAISE EXCEPTION 'Catalog current role authority shape is unexpected';
        END IF;
        definition := replace(definition, old_fragment, new_fragment);
        old_fragment := $old$      AND assurances.branch_id IS NULL
            AND assurances.action_code = contexts.capability$old$;
        new_fragment := $new$      AND (
              (contexts.operation = 'availability_transition'
                AND (assurances.branch_id IS NULL OR assurances.branch_id = contexts.branch_id))
              OR (contexts.operation <> 'availability_transition' AND assurances.branch_id IS NULL)
            )
            AND assurances.action_code = contexts.capability$new$;
        IF position(old_fragment IN definition) = 0 THEN
          RAISE EXCEPTION 'Catalog current MFA authority shape is unexpected';
        END IF;
        EXECUTE replace(definition, old_fragment, new_fragment);
      END;
      $migration$;
    SQL
  end

  def create_print_evidence!
    create_table :operations_print_jobs, id: :uuid do |table|
      table.references :organization, null: false, type: :uuid, foreign_key: { on_delete: :restrict }
      table.references :branch, null: false, type: :uuid, foreign_key: { on_delete: :restrict }
      table.references :original_print_job, type: :uuid,
        foreign_key: { to_table: :operations_print_jobs, on_delete: :restrict }
      table.string :source_kind, null: false, limit: 32
      table.uuid :source_id, null: false
      table.string :source_number, null: false, limit: 64
      table.string :intended_destination, null: false, limit: 32
      table.jsonb :document_snapshot, null: false
      table.string :document_fingerprint, null: false, limit: 64
      table.string :reprint_reason, limit: 500
      table.string :status, null: false, limit: 32
      table.uuid :requested_by_actor_id, null: false
      table.string :request_idempotency_key, null: false, limit: 200
      table.timestamp :requested_at, null: false, precision: 6
      table.timestamp :submitted_at, precision: 6
      table.timestamp :completed_at, precision: 6
      table.integer :lock_version, null: false, default: 0
      table.timestamps null: false
    end
    add_foreign_key :operations_print_jobs, :users,
      column: :requested_by_actor_id, on_delete: :restrict
    add_index :operations_print_jobs, [ :branch_id, :request_idempotency_key ],
      unique: true, name: "uq_operations_print_jobs_request"
    add_index :operations_print_jobs, [ :branch_id, :source_kind, :source_id, :requested_at ],
      name: "ix_operations_print_jobs_source"
    add_check_constraint :operations_print_jobs,
      "source_kind IN ('customer_receipt', 'preparation_ticket') AND " \
        "intended_destination IN ('receipt_counter', 'preparation_bar') AND " \
        "document_fingerprint ~ '^[0-9a-f]{64}$' AND " \
        "jsonb_typeof(document_snapshot) = 'object' AND " \
        "((original_print_job_id IS NULL AND reprint_reason IS NULL) OR " \
        "(original_print_job_id IS NOT NULL AND reprint_reason IS NOT NULL AND " \
        "length(btrim(reprint_reason)) BETWEEN 1 AND 500)) AND " \
        "status IN ('requested', 'submitted_to_browser', 'operator_confirmed', 'failed', 'unknown', 'fallback_used')",
      name: "operations_print_jobs_shape"

    create_table :operations_print_job_events, id: :uuid do |table|
      table.references :organization, null: false, type: :uuid, foreign_key: { on_delete: :restrict }
      table.references :branch, null: false, type: :uuid, foreign_key: { on_delete: :restrict }
      table.references :operations_print_job, null: false, type: :uuid,
        foreign_key: { on_delete: :restrict }, index: false
      table.string :event_type, null: false, limit: 32
      table.uuid :actor_id, null: false
      table.string :idempotency_key, null: false, limit: 200
      table.string :reason, limit: 500
      table.timestamp :occurred_at, null: false, precision: 6
      table.timestamp :created_at, null: false, precision: 6
    end
    add_foreign_key :operations_print_job_events, :users, column: :actor_id, on_delete: :restrict
    add_index :operations_print_job_events,
      [ :branch_id, :event_type, :idempotency_key ],
      unique: true, name: "uq_operations_print_job_events_request"
    add_check_constraint :operations_print_job_events,
      "event_type IN ('requested', 'submitted_to_browser', 'operator_confirmed', " \
        "'failed', 'unknown', 'fallback_used') AND " \
        "(event_type NOT IN ('failed', 'unknown', 'fallback_used') OR " \
        "(reason IS NOT NULL AND length(btrim(reason)) BETWEEN 1 AND 500))",
      name: "operations_print_job_events_shape"
  end

  def protect_append_only_history!
    execute <<~SQL
      CREATE FUNCTION public.protect_stage_c_history()
      RETURNS trigger LANGUAGE plpgsql SET search_path = pg_catalog, public
      AS $function$
      BEGIN
        RAISE EXCEPTION 'Stage C historical evidence is append-only'
          USING ERRCODE = '42501';
      END;
      $function$;

      CREATE TRIGGER order_table_reference_changes_immutable
        BEFORE UPDATE OR DELETE ON public.order_table_reference_changes
        FOR EACH ROW EXECUTE FUNCTION public.protect_stage_c_history();
      CREATE TRIGGER catalog_branch_availability_events_immutable
        BEFORE UPDATE OR DELETE ON public.catalog_branch_availability_events
        FOR EACH ROW EXECUTE FUNCTION public.protect_stage_c_history();
      CREATE TRIGGER preparation_handoff_events_immutable
        BEFORE UPDATE OR DELETE ON public.preparation_handoff_events
        FOR EACH ROW EXECUTE FUNCTION public.protect_stage_c_history();
      CREATE TRIGGER operations_print_job_events_immutable
        BEFORE UPDATE OR DELETE ON public.operations_print_job_events
        FOR EACH ROW EXECUTE FUNCTION public.protect_stage_c_history();

      REVOKE ALL ON TABLE public.order_table_reference_changes,
        public.catalog_branch_availability_events, public.preparation_handoffs,
        public.preparation_handoff_events, public.operations_print_jobs,
        public.operations_print_job_events FROM PUBLIC;
      REVOKE ALL ON FUNCTION public.protect_stage_c_history() FROM PUBLIC;
    SQL
  end
end
