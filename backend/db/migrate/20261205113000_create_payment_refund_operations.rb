class CreatePaymentRefundOperations < ActiveRecord::Migration[8.1]
  def up
    execute "SET LOCAL lock_timeout = '5s'"
    execute "SET LOCAL statement_timeout = '30s'"
    execute <<~SQL
      LOCK TABLE public.organization_audit_event_catalog, public.payments,
        public.payment_attempts IN SHARE ROW EXCLUSIVE MODE
    SQL
    execute Platform::AuditEvidence::Infrastructure::PosPaymentRefundRegistrations
      .catalog_insert_sql(catalog_table: "public.organization_audit_event_catalog")
    strengthen_payment_refund_state!
    create_refunds!
    create_approvals!
    create_execution_attempts!
    create_immutability!
  end

  def down
    raise ActiveRecord::IrreversibleMigration, "Payment refund financial history must be retained"
  end

  private

  def strengthen_payment_refund_state!
    add_check_constraint :payments, <<~SQL.squish,
      (funding_status = 'unpaid' AND successful_amount = 0 AND refunded_amount = 0)
      OR (funding_status = 'partially_paid' AND successful_amount > 0
          AND successful_amount < target_amount AND refunded_amount = 0)
      OR (funding_status = 'fully_paid' AND successful_amount = target_amount
          AND refunded_amount = 0)
      OR (funding_status = 'partially_refunded' AND successful_amount = target_amount
          AND refunded_amount > 0 AND refunded_amount < successful_amount)
      OR (funding_status = 'fully_refunded' AND successful_amount = target_amount
          AND refunded_amount = successful_amount)
    SQL
      name: "payments_refund_state_consistent",
      validate: false
    validate_check_constraint :payments, name: "payments_refund_state_consistent"
  end

  def create_refunds!
    create_table :payment_refunds, id: :uuid do |table|
      table.uuid :organization_id, null: false
      table.uuid :branch_id, null: false
      table.uuid :order_id, null: false
      table.references :payment, null: false, type: :uuid, foreign_key: true
      table.bigint :amount, null: false
      table.string :currency_code, null: false, limit: 3
      table.string :refund_method, null: false
      table.string :status, null: false, default: "requested"
      table.string :request_idempotency_key, null: false
      table.uuid :requested_by_actor_id, null: false
      table.datetime :requested_at, null: false
      table.datetime :approved_at
      table.datetime :succeeded_at
      table.string :latest_failure_code
      table.integer :lock_version, null: false, default: 0
      table.timestamps null: false
    end
    add_index :payment_refunds,
      [ :organization_id, :branch_id, :request_idempotency_key ],
      unique: true,
      name: "uq_payment_refund_request"
    add_index :payment_refunds, [ :payment_id, :status, :requested_at ],
      name: "ix_payment_refunds_payment_status"
    add_index :payment_refunds, [ :id, :payment_id ],
      unique: true,
      name: "uq_payment_refund_payment"
    add_check_constraint :payment_refunds,
      "amount > 0 AND currency_code = upper(currency_code) AND char_length(currency_code) = 3",
      name: "payment_refunds_money_valid"
    add_check_constraint :payment_refunds,
      "refund_method IN ('cash_manual', 'bank_transfer_manual', 'provider')",
      name: "payment_refunds_method_allowed"
    add_check_constraint :payment_refunds,
      "status IN ('requested', 'approved', 'execution_pending', 'failed', 'succeeded')",
      name: "payment_refunds_status_allowed"
    add_check_constraint :payment_refunds, <<~SQL.squish,
      (status = 'requested' AND approved_at IS NULL AND succeeded_at IS NULL)
      OR (status IN ('approved', 'execution_pending', 'failed')
          AND approved_at IS NOT NULL AND succeeded_at IS NULL)
      OR (status = 'succeeded' AND approved_at IS NOT NULL AND succeeded_at IS NOT NULL)
    SQL
      name: "payment_refunds_status_shape"
    add_foreign_key :payment_refunds, :organizations,
      column: :organization_id, on_delete: :restrict
    add_foreign_key :payment_refunds, :branches,
      column: :branch_id, on_delete: :restrict
    add_foreign_key :payment_refunds, :orders,
      column: [ :order_id, :branch_id ],
      primary_key: [ :id, :branch_id ],
      name: "fk_payment_refund_order_branch",
      on_delete: :restrict
    add_foreign_key :payment_refunds, :payments,
      column: [ :payment_id, :order_id ],
      primary_key: [ :id, :order_id ],
      name: "fk_payment_refund_payment_order",
      on_delete: :restrict
  end

  def create_approvals!
    create_table :payment_refund_approvals, id: :uuid do |table|
      table.references :payment_refund, null: false, type: :uuid,
        foreign_key: { on_delete: :restrict }, index: { unique: true }
      table.references :payment, null: false, type: :uuid, foreign_key: true
      authority_columns(table)
      table.string :idempotency_key, null: false
      table.bigint :transaction_id, null: false
      table.datetime :approved_at, null: false
      table.timestamps null: false
    end
    add_index :payment_refund_approvals,
      [ :payment_refund_id, :idempotency_key ],
      unique: true,
      name: "uq_payment_refund_approval_request"
    add_foreign_key :payment_refund_approvals, :payment_refunds,
      column: [ :payment_refund_id, :payment_id ],
      primary_key: [ :id, :payment_id ],
      name: "fk_payment_refund_approval_refund",
      on_delete: :restrict
  end

  def create_execution_attempts!
    create_table :payment_refund_execution_attempts, id: :uuid do |table|
      table.references :payment_refund, null: false, type: :uuid,
        foreign_key: { on_delete: :restrict }, index: false
      table.references :payment, null: false, type: :uuid, foreign_key: true
      table.integer :attempt_sequence, null: false
      table.string :outcome, null: false
      table.string :refund_method, null: false
      table.string :evidence_digest, limit: 64
      table.string :external_reference_digest, limit: 64
      table.string :failure_code
      table.string :idempotency_key, null: false
      authority_columns(table)
      table.bigint :transaction_id, null: false
      table.datetime :executed_at, null: false
      table.timestamps null: false
    end
    add_index :payment_refund_execution_attempts,
      [ :payment_refund_id, :attempt_sequence ],
      unique: true,
      name: "uq_payment_refund_execution_sequence"
    add_index :payment_refund_execution_attempts,
      [ :payment_refund_id, :idempotency_key ],
      unique: true,
      name: "uq_payment_refund_execution_request"
    add_check_constraint :payment_refund_execution_attempts,
      "outcome IN ('pending', 'failed', 'succeeded')",
      name: "payment_refund_execution_outcome_allowed"
    add_check_constraint :payment_refund_execution_attempts,
      "refund_method IN ('cash_manual', 'bank_transfer_manual', 'provider')",
      name: "payment_refund_execution_method_allowed"
    add_check_constraint :payment_refund_execution_attempts, <<~SQL.squish,
      (outcome = 'succeeded' AND refund_method = 'cash_manual'
        AND evidence_digest ~ '^[0-9a-f]{64}$'
        AND external_reference_digest IS NULL AND failure_code IS NULL)
      OR (outcome = 'succeeded' AND refund_method = 'bank_transfer_manual'
        AND evidence_digest ~ '^[0-9a-f]{64}$'
        AND external_reference_digest ~ '^[0-9a-f]{64}$' AND failure_code IS NULL)
      OR (outcome = 'pending' AND refund_method = 'provider'
        AND evidence_digest IS NULL AND external_reference_digest IS NULL
        AND failure_code = 'provider_not_configured')
      OR (outcome = 'failed' AND evidence_digest IS NULL
        AND external_reference_digest IS NULL
        AND failure_code IN ('manual_payout_interrupted', 'evidence_rejected',
          'provider_unavailable'))
    SQL
      name: "payment_refund_execution_evidence_shape"
    add_foreign_key :payment_refund_execution_attempts, :payment_refunds,
      column: [ :payment_refund_id, :payment_id ],
      primary_key: [ :id, :payment_id ],
      name: "fk_payment_refund_execution_refund",
      on_delete: :restrict
  end

  def authority_columns(table)
    table.uuid :actor_id, null: false
    table.uuid :session_id, null: false
    table.uuid :correlation_id, null: false
    table.uuid :role_assignment_reference, null: false
    table.uuid :employee_reference
    table.uuid :assurance_reference
    table.string :capability, null: false
    table.string :authority_kind, null: false
  end

  def create_immutability!
    execute <<~SQL
      CREATE FUNCTION public.protect_payment_refund_history()
      RETURNS trigger
      LANGUAGE plpgsql
      SET search_path = pg_catalog, pg_temp
      AS $function$
      BEGIN
        RAISE EXCEPTION 'Payment refund history is append-only' USING ERRCODE = '42501';
      END;
      $function$;
      CREATE TRIGGER payment_refund_approvals_immutable
        BEFORE UPDATE OR DELETE ON public.payment_refund_approvals
        FOR EACH ROW EXECUTE FUNCTION public.protect_payment_refund_history();
      CREATE TRIGGER payment_refund_execution_attempts_immutable
        BEFORE UPDATE OR DELETE ON public.payment_refund_execution_attempts
        FOR EACH ROW EXECUTE FUNCTION public.protect_payment_refund_history();
      REVOKE ALL ON TABLE public.payment_refunds, public.payment_refund_approvals,
        public.payment_refund_execution_attempts FROM PUBLIC;
      REVOKE ALL ON FUNCTION public.protect_payment_refund_history() FROM PUBLIC;
    SQL
  end
end
