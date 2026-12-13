class AddCashRecoveryControls < ActiveRecord::Migration[8.1]
  def up
    execute "SET LOCAL lock_timeout = '5s'"
    execute "SET LOCAL statement_timeout = '30s'"

    add_column :cash_sessions, :forced_close, :boolean, null: false, default: false
    add_column :cash_sessions, :forced_close_reason, :string, limit: 500
    remove_check_constraint :cash_sessions, name: "cash_sessions_close_shape"
    add_check_constraint :cash_sessions,
      <<~SQL.squish,
        (status = 'closed' AND closed_by_actor_id IS NOT NULL AND closed_at IS NOT NULL
          AND closing_counted_amount IS NOT NULL
          AND (variance_amount = 0 OR discrepancy_disposition IS NOT NULL OR forced_close))
        OR (status <> 'closed' AND closed_by_actor_id IS NULL AND closed_at IS NULL)
      SQL
      name: "cash_sessions_close_shape"
    add_check_constraint :cash_sessions,
      "(NOT forced_close AND forced_close_reason IS NULL) OR " \
        "(forced_close AND status = 'closed' AND length(btrim(forced_close_reason)) BETWEEN 1 AND 500)",
      name: "cash_sessions_forced_close_shape"

    remove_check_constraint :cash_counts, name: "cash_counts_type_allowed"
    add_check_constraint :cash_counts,
      "count_type IN ('opening', 'closing', 'handover', 'forced_close')",
      name: "cash_counts_type_allowed"

    create_table :cash_movement_authorizations, id: :uuid do |table|
      table.references :organization, null: false, type: :uuid, foreign_key: { on_delete: :restrict }
      table.references :branch, null: false, type: :uuid, foreign_key: { on_delete: :restrict }
      table.references :cash_session, null: false, type: :uuid, foreign_key: { on_delete: :restrict }
      table.references :cash_discrepancy, type: :uuid, foreign_key: { on_delete: :restrict }
      table.string :movement_type, null: false, limit: 32
      table.integer :direction, null: false, limit: 2
      table.bigint :amount, null: false
      table.string :source_classification, null: false, limit: 64
      table.string :reason, null: false, limit: 500
      table.string :approval_evidence_digest, null: false, limit: 64
      table.string :execution_evidence_digest, limit: 64
      table.string :status, null: false, limit: 16, default: "approved"
      table.uuid :approved_by_actor_id, null: false
      table.uuid :executed_by_actor_id
      table.string :approval_idempotency_key, null: false, limit: 200
      table.string :execution_idempotency_key, limit: 200
      table.timestamp :approved_at, null: false, precision: 6
      table.timestamp :executed_at, precision: 6
      table.timestamps null: false
    end
    add_index :cash_movement_authorizations, [ :branch_id, :approval_idempotency_key ],
      unique: true, name: "uq_cash_movement_authorizations_approval"
    add_index :cash_movement_authorizations, [ :id, :execution_idempotency_key ],
      unique: true, where: "execution_idempotency_key IS NOT NULL",
      name: "uq_cash_movement_authorizations_execution"
    add_index :cash_movement_authorizations, [ :branch_id, :execution_idempotency_key ],
      unique: true, where: "execution_idempotency_key IS NOT NULL",
      name: "uq_cash_movement_authorizations_branch_execution"
    add_foreign_key :cash_movement_authorizations, :users,
      column: :approved_by_actor_id, on_delete: :restrict
    add_foreign_key :cash_movement_authorizations, :users,
      column: :executed_by_actor_id, on_delete: :restrict
    add_check_constraint :cash_movement_authorizations,
      "movement_type IN ('top_up', 'correction') AND amount > 0",
      name: "cash_movement_authorizations_kind_amount"
    add_check_constraint :cash_movement_authorizations,
      "(movement_type = 'top_up' AND direction = 1 AND cash_discrepancy_id IS NULL) OR " \
        "(movement_type = 'correction' AND direction IN (-1, 1) AND cash_discrepancy_id IS NOT NULL)",
      name: "cash_movement_authorizations_direction_link"
    add_check_constraint :cash_movement_authorizations,
      "length(btrim(source_classification)) BETWEEN 1 AND 64 AND " \
        "length(btrim(reason)) BETWEEN 1 AND 500 AND " \
        "approval_evidence_digest ~ '^[0-9a-f]{64}$'",
      name: "cash_movement_authorizations_approval_evidence"
    add_check_constraint :cash_movement_authorizations,
      <<~SQL.squish,
        (status = 'approved' AND executed_by_actor_id IS NULL
          AND execution_idempotency_key IS NULL AND execution_evidence_digest IS NULL
          AND executed_at IS NULL)
        OR
        (status = 'executed' AND executed_by_actor_id IS NOT NULL
          AND executed_by_actor_id <> approved_by_actor_id
          AND execution_idempotency_key IS NOT NULL
          AND execution_evidence_digest ~ '^[0-9a-f]{64}$' AND executed_at IS NOT NULL)
      SQL
      name: "cash_movement_authorizations_execution_shape"

    execute <<~SQL
      CREATE TRIGGER cash_movement_authorizations_reject_delete
        BEFORE DELETE ON public.cash_movement_authorizations
        FOR EACH ROW EXECUTE FUNCTION public.protect_cash_record_deletion();
      REVOKE ALL ON TABLE public.cash_movement_authorizations FROM PUBLIC;
    SQL
  end

  def down
    raise ActiveRecord::IrreversibleMigration, "Cash recovery and movement authorization history must be retained"
  end
end
