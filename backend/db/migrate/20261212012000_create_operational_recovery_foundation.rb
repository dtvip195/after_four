class CreateOperationalRecoveryFoundation < ActiveRecord::Migration[8.1]
  def up
    execute "SET LOCAL lock_timeout = '5s'"
    execute "SET LOCAL statement_timeout = '30s'"
    create_cancellation_cases!
    create_preparation_recovery!
    install_guards!
  end

  def down
    raise ActiveRecord::IrreversibleMigration, "Cancellation and Preparation recovery history must be retained"
  end

  private

  def create_cancellation_cases!
    create_table :order_cancellation_cases, id: :uuid do |table|
      table.references :organization, null: false, type: :uuid, foreign_key: { on_delete: :restrict }
      table.references :branch, null: false, type: :uuid, foreign_key: { on_delete: :restrict }
      table.references :order, null: false, type: :uuid, foreign_key: { on_delete: :restrict }
      table.string :status, null: false, limit: 32
      table.string :order_status_snapshot, null: false, limit: 24
      table.string :payment_state_snapshot, null: false, limit: 32
      table.string :preparation_state_snapshot, null: false, limit: 32
      table.bigint :refund_required_amount, null: false, default: 0
      table.string :currency_code, null: false, limit: 3, default: "VND"
      table.string :reason, null: false, limit: 500
      table.uuid :requested_by_actor_id, null: false
      table.uuid :approved_by_actor_id
      table.uuid :executed_by_actor_id
      table.uuid :closed_by_actor_id
      table.string :request_idempotency_key, null: false, limit: 200
      table.string :approval_idempotency_key, limit: 200
      table.string :closure_idempotency_key, limit: 200
      table.timestamp :requested_at, null: false, precision: 6
      table.timestamp :approved_at, precision: 6
      table.timestamp :executed_at, precision: 6
      table.timestamp :closed_at, precision: 6
      table.integer :lock_version, null: false, default: 0
      table.timestamps null: false
    end
    add_index :order_cancellation_cases, :order_id,
      unique: true, where: "status IN ('awaiting_owner', 'executed')",
      name: "uq_order_cancellation_cases_active"
    add_index :order_cancellation_cases, [ :branch_id, :request_idempotency_key ],
      unique: true, name: "uq_order_cancellation_cases_request"
    add_foreign_key :order_cancellation_cases, :users, column: :requested_by_actor_id, on_delete: :restrict
    add_foreign_key :order_cancellation_cases, :users, column: :approved_by_actor_id, on_delete: :restrict
    add_foreign_key :order_cancellation_cases, :users, column: :executed_by_actor_id, on_delete: :restrict
    add_foreign_key :order_cancellation_cases, :users, column: :closed_by_actor_id, on_delete: :restrict
    add_check_constraint :order_cancellation_cases,
      "status IN ('awaiting_owner', 'executed', 'closed')",
      name: "order_cancellation_cases_status_allowed"
    add_check_constraint :order_cancellation_cases,
      "order_status_snapshot IN ('draft', 'confirmed', 'held', 'expired', 'cancelled', 'closed') AND " \
        "payment_state_snapshot IN ('unpaid', 'paid', 'unknown') AND " \
        "preparation_state_snapshot IN ('none', 'queued', 'in_progress', 'completed')",
      name: "order_cancellation_cases_snapshots_allowed"
    add_check_constraint :order_cancellation_cases,
      "refund_required_amount >= 0 AND currency_code = 'VND' AND " \
        "length(btrim(reason)) BETWEEN 1 AND 500",
      name: "order_cancellation_cases_business_shape"
    add_check_constraint :order_cancellation_cases,
      <<~SQL.squish,
        (status = 'awaiting_owner' AND approved_by_actor_id IS NULL AND approved_at IS NULL
          AND executed_by_actor_id IS NULL AND executed_at IS NULL
          AND closed_by_actor_id IS NULL AND closed_at IS NULL)
        OR
        (status = 'executed' AND executed_by_actor_id IS NOT NULL AND executed_at IS NOT NULL
          AND closed_by_actor_id IS NULL AND closed_at IS NULL)
        OR
        (status = 'closed' AND executed_by_actor_id IS NOT NULL AND executed_at IS NOT NULL
          AND closed_by_actor_id IS NOT NULL AND closed_at IS NOT NULL)
      SQL
      name: "order_cancellation_cases_lifecycle_shape"

    create_table :order_operational_case_events, id: :uuid do |table|
      table.references :organization, null: false, type: :uuid, foreign_key: { on_delete: :restrict }
      table.references :branch, null: false, type: :uuid, foreign_key: { on_delete: :restrict }
      table.references :order_cancellation_case, null: false, type: :uuid,
        foreign_key: { on_delete: :restrict }, index: false
      table.string :event_type, null: false, limit: 64
      table.uuid :actor_id, null: false
      table.string :idempotency_key, null: false, limit: 200
      table.jsonb :metadata, null: false, default: {}
      table.timestamp :occurred_at, null: false, precision: 6
      table.timestamp :created_at, null: false, precision: 6
    end
    add_index :order_operational_case_events,
      [ :order_cancellation_case_id, :event_type, :idempotency_key ],
      unique: true, name: "uq_order_operational_case_events_request"
    add_foreign_key :order_operational_case_events, :users, column: :actor_id, on_delete: :restrict
  end

  def create_preparation_recovery!
    create_table :preparation_cancellation_fences, id: :uuid do |table|
      table.references :organization, null: false, type: :uuid, foreign_key: { on_delete: :restrict }
      table.references :branch, null: false, type: :uuid, foreign_key: { on_delete: :restrict }
      table.references :order, null: false, type: :uuid, foreign_key: { on_delete: :restrict }
      table.references :order_cancellation_case, null: false, type: :uuid,
        foreign_key: { on_delete: :restrict }
      table.timestamp :fenced_at, null: false, precision: 6
      table.timestamp :created_at, null: false, precision: 6
    end
    add_index :preparation_cancellation_fences, :order_id,
      unique: true, name: "uq_preparation_cancellation_fences_order"
    add_index :preparation_cancellation_fences, :order_cancellation_case_id,
      unique: true, name: "uq_preparation_cancellation_fences_case"

    create_table :preparation_cancellation_consequences, id: :uuid do |table|
      table.references :organization, null: false, type: :uuid, foreign_key: { on_delete: :restrict }
      table.references :branch, null: false, type: :uuid, foreign_key: { on_delete: :restrict }
      table.references :order, null: false, type: :uuid, foreign_key: { on_delete: :restrict }
      table.references :order_cancellation_case, null: false, type: :uuid,
        foreign_key: { on_delete: :restrict }
      table.references :preparation_ticket, null: false, type: :uuid, foreign_key: { on_delete: :restrict }
      table.references :preparation_item, null: false, type: :uuid, foreign_key: { on_delete: :restrict }
      table.string :consequence_type, null: false, limit: 32
      table.string :source_status, null: false, limit: 24
      table.uuid :recorded_by_actor_id, null: false
      table.timestamp :recorded_at, null: false, precision: 6
      table.timestamp :created_at, null: false, precision: 6
    end
    add_index :preparation_cancellation_consequences,
      [ :order_cancellation_case_id, :preparation_item_id ],
      unique: true, name: "uq_preparation_cancellation_consequences_item"
    add_foreign_key :preparation_cancellation_consequences, :users,
      column: :recorded_by_actor_id, on_delete: :restrict
    add_check_constraint :preparation_cancellation_consequences,
      "consequence_type IN ('queued_cancelled', 'waste', 'customer_exception') AND " \
        "source_status IN ('queued', 'in_progress', 'completed')",
      name: "preparation_cancellation_consequences_allowed"

    create_table :preparation_remakes, id: :uuid do |table|
      table.references :organization, null: false, type: :uuid, foreign_key: { on_delete: :restrict }
      table.references :branch, null: false, type: :uuid, foreign_key: { on_delete: :restrict }
      table.references :order, null: false, type: :uuid, foreign_key: { on_delete: :restrict }
      table.references :order_cancellation_case, null: false, type: :uuid,
        foreign_key: { on_delete: :restrict }
      table.references :original_preparation_item, null: false, type: :uuid,
        foreign_key: { to_table: :preparation_items, on_delete: :restrict }
      table.string :status, null: false, limit: 24
      table.string :reason, null: false, limit: 500
      table.uuid :requested_by_actor_id, null: false
      table.uuid :approved_by_actor_id
      table.uuid :queued_by_actor_id
      table.string :request_idempotency_key, null: false, limit: 200
      table.string :approval_idempotency_key, limit: 200
      table.string :queue_idempotency_key, limit: 200
      table.timestamp :requested_at, null: false, precision: 6
      table.timestamp :approved_at, precision: 6
      table.timestamp :queued_at, precision: 6
      table.timestamps null: false
    end
    add_index :preparation_remakes, [ :branch_id, :request_idempotency_key ],
      unique: true, name: "uq_preparation_remakes_request"
    add_index :preparation_remakes,
      [ :order_cancellation_case_id, :original_preparation_item_id ],
      unique: true, where: "status IN ('requested', 'approved', 'queued')",
      name: "uq_preparation_remakes_active_item"
    add_foreign_key :preparation_remakes, :users, column: :requested_by_actor_id, on_delete: :restrict
    add_foreign_key :preparation_remakes, :users, column: :approved_by_actor_id, on_delete: :restrict
    add_foreign_key :preparation_remakes, :users, column: :queued_by_actor_id, on_delete: :restrict
    add_check_constraint :preparation_remakes,
      "status IN ('requested', 'approved', 'queued', 'completed', 'cancelled') AND " \
        "length(btrim(reason)) BETWEEN 1 AND 500",
      name: "preparation_remakes_business_shape"
    add_check_constraint :preparation_remakes,
      <<~SQL.squish,
        (status = 'requested' AND approved_by_actor_id IS NULL AND approved_at IS NULL
          AND queued_by_actor_id IS NULL AND queued_at IS NULL)
        OR
        (status = 'approved' AND approved_by_actor_id IS NOT NULL AND approved_at IS NOT NULL
          AND queued_by_actor_id IS NULL AND queued_at IS NULL)
        OR
        (status IN ('queued', 'completed', 'cancelled')
          AND approved_by_actor_id IS NOT NULL AND approved_at IS NOT NULL
          AND queued_by_actor_id IS NOT NULL AND queued_at IS NOT NULL)
      SQL
      name: "preparation_remakes_lifecycle_shape"
  end

  def install_guards!
    execute <<~SQL
      CREATE FUNCTION public.protect_operational_recovery_history()
      RETURNS trigger LANGUAGE plpgsql SET search_path = pg_catalog, public
      AS $function$
      BEGIN
        RAISE EXCEPTION 'Operational recovery history cannot be deleted'
          USING ERRCODE = '42501';
      END;
      $function$;

      CREATE FUNCTION public.guard_cancelled_order_mutation()
      RETURNS trigger LANGUAGE plpgsql SET search_path = pg_catalog, public
      AS $function$
      DECLARE v_order_id uuid;
      BEGIN
        v_order_id := CASE WHEN TG_TABLE_NAME = 'orders' THEN OLD.id ELSE COALESCE(NEW.order_id, OLD.order_id) END;
        IF EXISTS (
          SELECT 1 FROM public.order_cancellation_cases
           WHERE order_id = v_order_id AND status IN ('executed', 'closed')
        ) THEN
          RAISE EXCEPTION 'Operationally cancelled Order is immutable' USING ERRCODE = '42501';
        END IF;
        RETURN COALESCE(NEW, OLD);
      END;
      $function$;

      CREATE FUNCTION public.guard_cancelled_payment_success()
      RETURNS trigger LANGUAGE plpgsql SET search_path = pg_catalog, public
      AS $function$
      BEGIN
        IF NEW.status = 'succeeded' AND (TG_OP = 'INSERT' OR OLD.status IS DISTINCT FROM NEW.status)
          AND EXISTS (
            SELECT 1 FROM public.payments AS payments
            JOIN public.order_cancellation_cases AS cases ON cases.order_id = payments.order_id
            WHERE payments.id = NEW.payment_id AND cases.status IN ('executed', 'closed')
          ) THEN
          RAISE EXCEPTION 'Cancelled Order cannot receive a new successful Payment'
            USING ERRCODE = '42501';
        END IF;
        RETURN NEW;
      END;
      $function$;

      CREATE FUNCTION public.guard_fenced_preparation_start()
      RETURNS trigger LANGUAGE plpgsql SET search_path = pg_catalog, public
      AS $function$
      BEGIN
        IF OLD.status = 'queued' AND NEW.status = 'in_progress' AND EXISTS (
          SELECT 1 FROM public.preparation_cancellation_fences WHERE order_id = NEW.order_id
        ) THEN
          RAISE EXCEPTION 'Cancelled Order Preparation is fenced' USING ERRCODE = '42501';
        END IF;
        RETURN NEW;
      END;
      $function$;

      CREATE TRIGGER orders_cancelled_mutation_guard
        BEFORE UPDATE OR DELETE ON public.orders
        FOR EACH ROW EXECUTE FUNCTION public.guard_cancelled_order_mutation();
      CREATE TRIGGER order_items_cancelled_mutation_guard
        BEFORE INSERT OR UPDATE OR DELETE ON public.order_items
        FOR EACH ROW EXECUTE FUNCTION public.guard_cancelled_order_mutation();
      CREATE TRIGGER payment_attempts_cancelled_success_guard
        BEFORE INSERT OR UPDATE ON public.payment_attempts
        FOR EACH ROW EXECUTE FUNCTION public.guard_cancelled_payment_success();
      CREATE TRIGGER preparation_items_cancellation_fence
        BEFORE UPDATE ON public.preparation_items
        FOR EACH ROW EXECUTE FUNCTION public.guard_fenced_preparation_start();

      CREATE TRIGGER order_cancellation_cases_reject_delete
        BEFORE DELETE ON public.order_cancellation_cases
        FOR EACH ROW EXECUTE FUNCTION public.protect_operational_recovery_history();
      CREATE TRIGGER order_operational_case_events_immutable
        BEFORE UPDATE OR DELETE ON public.order_operational_case_events
        FOR EACH ROW EXECUTE FUNCTION public.protect_operational_recovery_history();
      CREATE TRIGGER preparation_cancellation_fences_reject_delete
        BEFORE DELETE ON public.preparation_cancellation_fences
        FOR EACH ROW EXECUTE FUNCTION public.protect_operational_recovery_history();
      CREATE TRIGGER preparation_cancellation_consequences_immutable
        BEFORE UPDATE OR DELETE ON public.preparation_cancellation_consequences
        FOR EACH ROW EXECUTE FUNCTION public.protect_operational_recovery_history();
      CREATE TRIGGER preparation_remakes_reject_delete
        BEFORE DELETE ON public.preparation_remakes
        FOR EACH ROW EXECUTE FUNCTION public.protect_operational_recovery_history();

      REVOKE ALL ON TABLE public.order_cancellation_cases, public.order_operational_case_events,
        public.preparation_cancellation_fences, public.preparation_cancellation_consequences,
        public.preparation_remakes FROM PUBLIC;
      REVOKE ALL ON FUNCTION public.protect_operational_recovery_history(),
        public.guard_cancelled_order_mutation(), public.guard_cancelled_payment_success(),
        public.guard_fenced_preparation_start() FROM PUBLIC;
    SQL
  end
end
