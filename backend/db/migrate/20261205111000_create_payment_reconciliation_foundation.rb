class CreatePaymentReconciliationFoundation < ActiveRecord::Migration[8.1]
  LOCK_TIMEOUT = "5s"
  STATEMENT_TIMEOUT = "30s"

  def up
    execute "SET LOCAL lock_timeout = '#{LOCK_TIMEOUT}'"
    execute "SET LOCAL statement_timeout = '#{STATEMENT_TIMEOUT}'"
    execute <<~SQL
      LOCK TABLE public.organization_audit_event_catalog, public.payments,
        public.payment_attempts IN SHARE ROW EXCLUSIVE MODE
    SQL
    execute Platform::AuditEvidence::Infrastructure::PosPaymentReconciliationRegistrations
      .catalog_insert_sql(catalog_table: "public.organization_audit_event_catalog")

    create_evidence!
    create_cases!
    create_decisions!
    create_immutability!
  end

  def down
    raise ActiveRecord::IrreversibleMigration,
      "Payment reconciliation evidence and decisions must be retained"
  end

  private

  def create_evidence!
    create_table :payment_reconciliation_evidence, id: :uuid do |table|
      table.uuid :organization_id, null: false
      table.uuid :branch_id, null: false
      table.uuid :order_id, null: false
      table.references :payment, null: false, type: :uuid, foreign_key: true
      table.string :source_type, null: false
      table.string :classification, null: false
      table.bigint :amount, null: false
      table.string :currency_code, null: false, limit: 3
      table.string :external_reference_digest, null: false, limit: 64
      table.string :evidence_digest, null: false, limit: 64
      table.string :idempotency_key, null: false
      table.uuid :recorded_by_actor_id, null: false
      table.datetime :observed_at, null: false
      table.timestamps null: false
    end
    add_index :payment_reconciliation_evidence,
      [ :organization_id, :branch_id, :idempotency_key ],
      unique: true,
      name: "uq_payment_reconciliation_evidence_request"
    add_index :payment_reconciliation_evidence,
      [ :organization_id, :external_reference_digest ],
      name: "ix_payment_reconciliation_external_reference"
    add_index :payment_reconciliation_evidence,
      [ :id, :payment_id ],
      unique: true,
      name: "uq_payment_reconciliation_evidence_payment"
    add_check_constraint :payment_reconciliation_evidence,
      "source_type IN ('customer_claim', 'bank_observation')",
      name: "payment_reconciliation_evidence_source_allowed"
    add_check_constraint :payment_reconciliation_evidence,
      "classification IN ('claim_only', 'unmatched', 'underpayment', 'exact', " \
        "'overpayment', 'duplicate', 'conflict')",
      name: "payment_reconciliation_evidence_classification_allowed"
    add_check_constraint :payment_reconciliation_evidence,
      "amount > 0 AND currency_code = upper(currency_code) AND char_length(currency_code) = 3",
      name: "payment_reconciliation_evidence_money_valid"
    add_check_constraint :payment_reconciliation_evidence,
      "external_reference_digest ~ '^[0-9a-f]{64}$' " \
        "AND evidence_digest ~ '^[0-9a-f]{64}$'",
      name: "payment_reconciliation_evidence_digests_valid"
    add_foreign_key :payment_reconciliation_evidence, :organizations,
      column: :organization_id, on_delete: :restrict
    add_foreign_key :payment_reconciliation_evidence, :branches,
      column: :branch_id, on_delete: :restrict
    add_foreign_key :payment_reconciliation_evidence, :orders,
      column: :order_id, on_delete: :restrict
  end

  def create_cases!
    create_table :payment_reconciliation_cases, id: :uuid do |table|
      table.uuid :organization_id, null: false
      table.uuid :branch_id, null: false
      table.uuid :order_id, null: false
      table.references :payment, null: false, type: :uuid, foreign_key: true
      table.uuid :evidence_id, null: false
      table.string :classification, null: false
      table.string :status, null: false, default: "open"
      table.uuid :opened_by_actor_id, null: false
      table.datetime :opened_at, null: false
      table.datetime :resolved_at
      table.integer :lock_version, null: false, default: 0
      table.timestamps null: false
    end
    add_index :payment_reconciliation_cases, :evidence_id, unique: true
    add_index :payment_reconciliation_cases, [ :branch_id, :status, :opened_at ],
      name: "ix_payment_reconciliation_cases_queue"
    add_index :payment_reconciliation_cases, [ :id, :payment_id ],
      unique: true,
      name: "uq_payment_reconciliation_case_payment"
    add_check_constraint :payment_reconciliation_cases,
      "classification IN ('claim_only', 'unmatched', 'underpayment', 'exact', " \
        "'overpayment', 'duplicate', 'conflict')",
      name: "payment_reconciliation_cases_classification_allowed"
    add_check_constraint :payment_reconciliation_cases,
      "status IN ('open', 'approved', 'rejected')",
      name: "payment_reconciliation_cases_status_allowed"
    add_check_constraint :payment_reconciliation_cases,
      "(status = 'open' AND resolved_at IS NULL) OR " \
        "(status IN ('approved', 'rejected') AND resolved_at IS NOT NULL)",
      name: "payment_reconciliation_cases_resolution_shape"
    add_foreign_key :payment_reconciliation_cases, :payment_reconciliation_evidence,
      column: [ :evidence_id, :payment_id ],
      primary_key: [ :id, :payment_id ],
      name: "fk_payment_reconciliation_case_evidence",
      on_delete: :restrict
    add_foreign_key :payment_reconciliation_cases, :organizations,
      column: :organization_id, on_delete: :restrict
    add_foreign_key :payment_reconciliation_cases, :branches,
      column: :branch_id, on_delete: :restrict
    add_foreign_key :payment_reconciliation_cases, :orders,
      column: :order_id, on_delete: :restrict
  end

  def create_decisions!
    create_table :payment_reconciliation_decisions, id: :uuid do |table|
      table.references :payment_reconciliation_case, null: false, type: :uuid,
        foreign_key: { on_delete: :restrict }, index: false
      table.references :payment, null: false, type: :uuid, foreign_key: true
      table.uuid :evidence_id, null: false
      table.integer :decision_sequence, null: false
      table.string :decision, null: false
      table.string :reason_digest, null: false, limit: 64
      table.string :idempotency_key, null: false
      table.uuid :actor_id, null: false
      table.uuid :session_id, null: false
      table.uuid :correlation_id, null: false
      table.uuid :role_assignment_reference, null: false
      table.uuid :employee_reference
      table.uuid :assurance_reference
      table.string :capability, null: false
      table.string :authority_kind, null: false
      table.bigint :transaction_id, null: false
      table.datetime :decided_at, null: false
      table.timestamps null: false
    end
    add_index :payment_reconciliation_decisions,
      [ :payment_reconciliation_case_id, :decision_sequence ],
      unique: true,
      name: "uq_payment_reconciliation_decision_sequence"
    add_index :payment_reconciliation_decisions,
      [ :payment_reconciliation_case_id, :idempotency_key ],
      unique: true,
      name: "uq_payment_reconciliation_decision_request"
    add_check_constraint :payment_reconciliation_decisions,
      "decision IN ('approved', 'rejected', 'reopened')",
      name: "payment_reconciliation_decisions_decision_allowed"
    add_check_constraint :payment_reconciliation_decisions,
      "reason_digest ~ '^[0-9a-f]{64}$'",
      name: "payment_reconciliation_decisions_reason_digest_valid"
    add_foreign_key :payment_reconciliation_decisions, :payment_reconciliation_cases,
      column: [ :payment_reconciliation_case_id, :payment_id ],
      primary_key: [ :id, :payment_id ],
      name: "fk_payment_reconciliation_decision_case",
      on_delete: :restrict
    add_foreign_key :payment_reconciliation_decisions, :payment_reconciliation_evidence,
      column: [ :evidence_id, :payment_id ],
      primary_key: [ :id, :payment_id ],
      name: "fk_payment_reconciliation_decision_evidence",
      on_delete: :restrict
  end

  def create_immutability!
    execute <<~SQL
      CREATE FUNCTION public.protect_payment_reconciliation_history()
      RETURNS trigger
      LANGUAGE plpgsql
      SET search_path = pg_catalog, pg_temp
      AS $function$
      BEGIN
        RAISE EXCEPTION 'Payment reconciliation history is append-only' USING ERRCODE = '42501';
      END;
      $function$;
      CREATE TRIGGER payment_reconciliation_evidence_immutable
        BEFORE UPDATE OR DELETE ON public.payment_reconciliation_evidence
        FOR EACH ROW EXECUTE FUNCTION public.protect_payment_reconciliation_history();
      CREATE TRIGGER payment_reconciliation_decisions_immutable
        BEFORE UPDATE OR DELETE ON public.payment_reconciliation_decisions
        FOR EACH ROW EXECUTE FUNCTION public.protect_payment_reconciliation_history();
      REVOKE ALL ON TABLE public.payment_reconciliation_evidence,
        public.payment_reconciliation_cases,
        public.payment_reconciliation_decisions FROM PUBLIC;
      REVOKE ALL ON FUNCTION public.protect_payment_reconciliation_history() FROM PUBLIC;
    SQL
  end
end
