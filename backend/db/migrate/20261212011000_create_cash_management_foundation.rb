class CreateCashManagementFoundation < ActiveRecord::Migration[8.1]
  def up
    execute "SET LOCAL lock_timeout = '5s'"
    execute "SET LOCAL statement_timeout = '30s'"
    create_drawers!
    create_sessions!
    create_movements!
    create_counts!
    create_handovers!
    create_discrepancies!
    protect_history!
  end

  def down
    raise ActiveRecord::IrreversibleMigration, "Cash custody and financial history must be retained"
  end

  private

  def create_drawers!
    create_table :cash_drawers, id: :uuid do |table|
      table.references :organization, null: false, type: :uuid, foreign_key: { on_delete: :restrict }
      table.references :branch, null: false, type: :uuid, foreign_key: { on_delete: :restrict }
      table.string :code, null: false, limit: 32, default: "SHARED"
      table.string :currency_code, null: false, limit: 3, default: "VND"
      table.string :status, null: false, limit: 16, default: "active"
      table.timestamps null: false
    end
    add_index :cash_drawers, :branch_id, unique: true, name: "uq_cash_drawers_branch"
    add_index :cash_drawers, [ :id, :branch_id ], unique: true, name: "uq_cash_drawers_id_branch"
    add_check_constraint :cash_drawers, "code = 'SHARED'", name: "cash_drawers_single_code"
    add_check_constraint :cash_drawers, "currency_code = 'VND'", name: "cash_drawers_currency_vnd"
    add_check_constraint :cash_drawers, "status = 'active'", name: "cash_drawers_active_only"
  end

  def create_sessions!
    create_table :cash_sessions, id: :uuid do |table|
      table.references :organization, null: false, type: :uuid, foreign_key: { on_delete: :restrict }
      table.references :branch, null: false, type: :uuid, foreign_key: { on_delete: :restrict }
      table.references :cash_drawer, null: false, type: :uuid, foreign_key: { on_delete: :restrict }
      table.references :previous_cash_session, type: :uuid,
        foreign_key: { to_table: :cash_sessions, on_delete: :restrict }
      table.date :operating_day, null: false
      table.integer :sequence, null: false
      table.string :status, null: false, limit: 32
      table.uuid :custodian_actor_id, null: false
      table.bigint :opening_expected_amount, null: false
      table.bigint :opening_counted_amount, null: false
      table.bigint :closing_expected_amount
      table.bigint :closing_counted_amount
      table.bigint :variance_amount
      table.string :count_reason, limit: 500
      table.string :discrepancy_disposition, limit: 64
      table.string :disposition_reason, limit: 500
      table.uuid :disposition_actor_id
      table.timestamp :opened_at, null: false, precision: 6
      table.timestamp :counted_at, precision: 6
      table.timestamp :disposed_at, precision: 6
      table.uuid :closed_by_actor_id
      table.timestamp :closed_at, precision: 6
      table.string :open_idempotency_key, null: false, limit: 200
      table.string :close_idempotency_key, limit: 200
      table.integer :lock_version, null: false, default: 0
      table.timestamps null: false
    end
    add_index :cash_sessions, [ :cash_drawer_id, :operating_day, :sequence ],
      unique: true, name: "uq_cash_sessions_drawer_day_sequence"
    add_index :cash_sessions, [ :branch_id, :open_idempotency_key ],
      unique: true, name: "uq_cash_sessions_open_request"
    add_index :cash_sessions, [ :branch_id, :close_idempotency_key ],
      unique: true, where: "close_idempotency_key IS NOT NULL",
      name: "uq_cash_sessions_close_request"
    add_index :cash_sessions, :cash_drawer_id,
      unique: true,
      where: "status IN ('open', 'counting', 'discrepancy_review', 'handover_pending')",
      name: "uq_cash_sessions_one_active_per_drawer"
    add_index :cash_sessions, [ :branch_id, :operating_day, :status ],
      name: "ix_cash_sessions_branch_day_status"
    add_foreign_key :cash_sessions, :cash_drawers,
      column: [ :cash_drawer_id, :branch_id ], primary_key: [ :id, :branch_id ],
      name: "fk_cash_sessions_drawer_branch", on_delete: :restrict
    add_foreign_key :cash_sessions, :users, column: :custodian_actor_id, on_delete: :restrict
    add_foreign_key :cash_sessions, :users, column: :closed_by_actor_id, on_delete: :restrict
    add_foreign_key :cash_sessions, :users, column: :disposition_actor_id, on_delete: :restrict
    add_check_constraint :cash_sessions,
      "status IN ('open', 'counting', 'discrepancy_review', 'handover_pending', 'closed')",
      name: "cash_sessions_status_allowed"
    add_check_constraint :cash_sessions,
      "sequence > 0 AND opening_expected_amount >= 0 AND opening_counted_amount >= 0",
      name: "cash_sessions_opening_valid"
    add_check_constraint :cash_sessions,
      <<~SQL.squish,
        (closing_counted_amount IS NULL AND closing_expected_amount IS NULL
          AND variance_amount IS NULL AND counted_at IS NULL)
        OR
        (closing_counted_amount >= 0 AND closing_expected_amount >= 0
          AND variance_amount = closing_counted_amount - closing_expected_amount
          AND counted_at IS NOT NULL)
      SQL
      name: "cash_sessions_count_shape"
    add_check_constraint :cash_sessions,
      <<~SQL.squish,
        (variance_amount IS NULL OR variance_amount = 0 OR length(btrim(count_reason)) BETWEEN 1 AND 500)
      SQL
      name: "cash_sessions_variance_reason_required"
    add_check_constraint :cash_sessions,
      <<~SQL.squish,
        (discrepancy_disposition IS NULL AND disposition_reason IS NULL
          AND disposition_actor_id IS NULL AND disposed_at IS NULL)
        OR
        (variance_amount <> 0
          AND discrepancy_disposition IN ('count_confirmed', 'custody_exception',
            'source_evidence_missing', 'linked_correction_required')
          AND length(btrim(disposition_reason)) BETWEEN 1 AND 500
          AND disposition_actor_id IS NOT NULL AND disposed_at IS NOT NULL)
      SQL
      name: "cash_sessions_disposition_shape"
    add_check_constraint :cash_sessions,
      <<~SQL.squish,
        (status = 'closed' AND closed_by_actor_id IS NOT NULL AND closed_at IS NOT NULL
          AND closing_counted_amount IS NOT NULL
          AND (variance_amount = 0 OR discrepancy_disposition IS NOT NULL))
        OR (status <> 'closed' AND closed_by_actor_id IS NULL AND closed_at IS NULL)
      SQL
      name: "cash_sessions_close_shape"
  end

  def create_movements!
    create_table :cash_movements, id: :uuid do |table|
      table.references :organization, null: false, type: :uuid, foreign_key: { on_delete: :restrict }
      table.references :branch, null: false, type: :uuid, foreign_key: { on_delete: :restrict }
      table.references :cash_session, null: false, type: :uuid, foreign_key: { on_delete: :restrict }
      table.string :movement_type, null: false, limit: 32
      table.integer :direction, null: false, limit: 2
      table.bigint :amount, null: false
      table.string :currency_code, null: false, limit: 3, default: "VND"
      table.string :source_type, null: false, limit: 64
      table.uuid :source_id, null: false
      table.uuid :actor_id, null: false
      table.string :evidence_digest, limit: 64
      table.timestamp :occurred_at, null: false, precision: 6
      table.timestamp :created_at, null: false, precision: 6
    end
    add_index :cash_movements, [ :source_type, :source_id ],
      unique: true, name: "uq_cash_movements_source"
    add_index :cash_movements, [ :cash_session_id, :occurred_at, :id ],
      name: "ix_cash_movements_session_time"
    add_foreign_key :cash_movements, :users, column: :actor_id, on_delete: :restrict
    add_check_constraint :cash_movements,
      "movement_type IN ('customer_receipt', 'cash_refund', 'top_up', 'correction')",
      name: "cash_movements_type_allowed"
    add_check_constraint :cash_movements,
      <<~SQL.squish,
        (movement_type IN ('customer_receipt', 'top_up') AND direction = 1)
        OR (movement_type = 'cash_refund' AND direction = -1)
        OR (movement_type = 'correction' AND direction IN (-1, 1))
      SQL
      name: "cash_movements_direction_valid"
    add_check_constraint :cash_movements, "amount > 0 AND currency_code = 'VND'",
      name: "cash_movements_money_valid"
    add_check_constraint :cash_movements,
      "evidence_digest IS NULL OR evidence_digest ~ '^[0-9a-f]{64}$'",
      name: "cash_movements_digest_valid"
  end

  def create_counts!
    create_table :cash_counts, id: :uuid do |table|
      table.references :organization, null: false, type: :uuid, foreign_key: { on_delete: :restrict }
      table.references :branch, null: false, type: :uuid, foreign_key: { on_delete: :restrict }
      table.references :cash_session, null: false, type: :uuid, foreign_key: { on_delete: :restrict }
      table.string :count_type, null: false, limit: 24
      table.bigint :expected_amount, null: false
      table.bigint :actual_amount, null: false
      table.bigint :variance_amount, null: false
      table.uuid :actor_id, null: false
      table.string :reason, limit: 500
      table.string :idempotency_key, null: false, limit: 200
      table.timestamp :counted_at, null: false, precision: 6
      table.timestamp :created_at, null: false, precision: 6
    end
    add_index :cash_counts, [ :cash_session_id, :count_type, :idempotency_key ],
      unique: true, name: "uq_cash_counts_request"
    add_index :cash_counts, [ :branch_id, :count_type, :idempotency_key ],
      unique: true, name: "uq_cash_counts_branch_request"
    add_foreign_key :cash_counts, :users, column: :actor_id, on_delete: :restrict
    add_check_constraint :cash_counts,
      "count_type IN ('opening', 'closing', 'handover')", name: "cash_counts_type_allowed"
    add_check_constraint :cash_counts,
      "expected_amount >= 0 AND actual_amount >= 0 AND variance_amount = actual_amount - expected_amount",
      name: "cash_counts_amounts_valid"
    add_check_constraint :cash_counts,
      "variance_amount = 0 OR length(btrim(reason)) BETWEEN 1 AND 500",
      name: "cash_counts_variance_reason_required"
  end

  def create_handovers!
    create_table :cash_handovers, id: :uuid do |table|
      table.references :organization, null: false, type: :uuid, foreign_key: { on_delete: :restrict }
      table.references :branch, null: false, type: :uuid, foreign_key: { on_delete: :restrict }
      table.references :outgoing_cash_session, null: false, type: :uuid,
        foreign_key: { to_table: :cash_sessions, on_delete: :restrict }
      table.references :incoming_cash_session, type: :uuid,
        foreign_key: { to_table: :cash_sessions, on_delete: :restrict }
      table.uuid :outgoing_actor_id, null: false
      table.uuid :incoming_actor_id, null: false
      table.bigint :expected_amount, null: false
      table.bigint :actual_amount, null: false
      table.bigint :variance_amount, null: false
      table.string :reason, limit: 500
      table.string :status, null: false, limit: 16, default: "pending"
      table.string :request_idempotency_key, null: false, limit: 200
      table.string :acceptance_idempotency_key, limit: 200
      table.timestamp :requested_at, null: false, precision: 6
      table.timestamp :accepted_at, precision: 6
      table.timestamps null: false
    end
    add_index :cash_handovers, [ :outgoing_cash_session_id, :request_idempotency_key ],
      unique: true, name: "uq_cash_handovers_request"
    add_index :cash_handovers, [ :branch_id, :request_idempotency_key ],
      unique: true, name: "uq_cash_handovers_branch_request"
    add_index :cash_handovers, [ :branch_id, :acceptance_idempotency_key ],
      unique: true, where: "acceptance_idempotency_key IS NOT NULL",
      name: "uq_cash_handovers_acceptance_request"
    add_index :cash_handovers, :outgoing_cash_session_id,
      unique: true, where: "status = 'pending'", name: "uq_cash_handovers_one_pending"
    add_index :cash_handovers, :incoming_cash_session_id,
      unique: true, where: "incoming_cash_session_id IS NOT NULL",
      name: "uq_cash_handovers_incoming_session"
    add_foreign_key :cash_handovers, :users, column: :outgoing_actor_id, on_delete: :restrict
    add_foreign_key :cash_handovers, :users, column: :incoming_actor_id, on_delete: :restrict
    add_check_constraint :cash_handovers, "outgoing_actor_id <> incoming_actor_id",
      name: "cash_handovers_distinct_actors"
    add_check_constraint :cash_handovers,
      "expected_amount >= 0 AND actual_amount >= 0 AND variance_amount = actual_amount - expected_amount",
      name: "cash_handovers_amounts_valid"
    add_check_constraint :cash_handovers,
      "variance_amount = 0 OR length(btrim(reason)) BETWEEN 1 AND 500",
      name: "cash_handovers_variance_reason_required"
    add_check_constraint :cash_handovers,
      <<~SQL.squish,
        (status = 'pending' AND incoming_cash_session_id IS NULL
          AND acceptance_idempotency_key IS NULL AND accepted_at IS NULL)
        OR (status = 'accepted' AND incoming_cash_session_id IS NOT NULL
          AND acceptance_idempotency_key IS NOT NULL AND accepted_at IS NOT NULL)
      SQL
      name: "cash_handovers_status_shape"
  end

  def create_discrepancies!
    create_table :cash_discrepancies, id: :uuid do |table|
      table.references :organization, null: false, type: :uuid, foreign_key: { on_delete: :restrict }
      table.references :branch, null: false, type: :uuid, foreign_key: { on_delete: :restrict }
      table.references :cash_session, null: false, type: :uuid, foreign_key: { on_delete: :restrict }
      table.references :cash_count, type: :uuid, foreign_key: { on_delete: :restrict }
      table.string :kind, null: false, limit: 32
      table.bigint :variance_amount, null: false
      table.string :reason, null: false, limit: 500
      table.string :status, null: false, limit: 16, default: "open"
      table.string :disposition, limit: 64
      table.string :disposition_reason, limit: 500
      table.uuid :disposed_by_actor_id
      table.string :disposition_idempotency_key, limit: 200
      table.timestamp :opened_at, null: false, precision: 6
      table.timestamp :disposed_at, precision: 6
      table.timestamps null: false
    end
    add_index :cash_discrepancies, :cash_session_id,
      unique: true, where: "status = 'open'", name: "uq_cash_discrepancies_one_open"
    add_index :cash_discrepancies, [ :cash_session_id, :disposition_idempotency_key ],
      unique: true, where: "disposition_idempotency_key IS NOT NULL",
      name: "uq_cash_discrepancies_disposition_request"
    add_index :cash_discrepancies, [ :branch_id, :disposition_idempotency_key ],
      unique: true, where: "disposition_idempotency_key IS NOT NULL",
      name: "uq_cash_discrepancies_branch_disposition"
    add_foreign_key :cash_discrepancies, :users,
      column: :disposed_by_actor_id, on_delete: :restrict
    add_check_constraint :cash_discrepancies,
      "kind IN ('opening', 'closing', 'handover', 'forced_close') AND variance_amount <> 0",
      name: "cash_discrepancies_kind_variance_valid"
    add_check_constraint :cash_discrepancies,
      <<~SQL.squish,
        (status = 'open' AND disposition IS NULL AND disposition_reason IS NULL
          AND disposed_by_actor_id IS NULL AND disposition_idempotency_key IS NULL
          AND disposed_at IS NULL)
        OR
        (status = 'disposed'
          AND disposition IN ('count_confirmed', 'custody_exception',
            'source_evidence_missing', 'linked_correction_required')
          AND length(btrim(disposition_reason)) BETWEEN 1 AND 500
          AND disposed_by_actor_id IS NOT NULL AND disposition_idempotency_key IS NOT NULL
          AND disposed_at IS NOT NULL)
      SQL
      name: "cash_discrepancies_status_shape"
  end

  def protect_history!
    execute <<~SQL
      CREATE FUNCTION public.protect_cash_immutable_history()
      RETURNS trigger LANGUAGE plpgsql SET search_path = pg_catalog, public
      AS $function$
      BEGIN
        RAISE EXCEPTION 'Cash financial history is immutable' USING ERRCODE = '42501';
      END;
      $function$;

      CREATE FUNCTION public.protect_cash_record_deletion()
      RETURNS trigger LANGUAGE plpgsql SET search_path = pg_catalog, public
      AS $function$
      BEGIN
        RAISE EXCEPTION 'Cash custody history cannot be deleted' USING ERRCODE = '42501';
      END;
      $function$;

      CREATE TRIGGER cash_movements_immutable
        BEFORE UPDATE OR DELETE ON public.cash_movements
        FOR EACH ROW EXECUTE FUNCTION public.protect_cash_immutable_history();
      CREATE TRIGGER cash_counts_immutable
        BEFORE UPDATE OR DELETE ON public.cash_counts
        FOR EACH ROW EXECUTE FUNCTION public.protect_cash_immutable_history();
      CREATE TRIGGER cash_drawers_reject_delete
        BEFORE DELETE ON public.cash_drawers
        FOR EACH ROW EXECUTE FUNCTION public.protect_cash_record_deletion();
      CREATE TRIGGER cash_sessions_reject_delete
        BEFORE DELETE ON public.cash_sessions
        FOR EACH ROW EXECUTE FUNCTION public.protect_cash_record_deletion();
      CREATE TRIGGER cash_handovers_reject_delete
        BEFORE DELETE ON public.cash_handovers
        FOR EACH ROW EXECUTE FUNCTION public.protect_cash_record_deletion();
      CREATE TRIGGER cash_discrepancies_reject_delete
        BEFORE DELETE ON public.cash_discrepancies
        FOR EACH ROW EXECUTE FUNCTION public.protect_cash_record_deletion();

      REVOKE ALL ON TABLE public.cash_drawers, public.cash_sessions, public.cash_movements,
        public.cash_counts, public.cash_handovers, public.cash_discrepancies FROM PUBLIC;
      REVOKE ALL ON FUNCTION public.protect_cash_immutable_history(),
        public.protect_cash_record_deletion() FROM PUBLIC;
    SQL
  end
end
