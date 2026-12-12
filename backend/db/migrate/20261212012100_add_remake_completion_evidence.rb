class AddRemakeCompletionEvidence < ActiveRecord::Migration[8.1]
  def up
    execute "SET LOCAL lock_timeout = '5s'"
    execute "SET LOCAL statement_timeout = '30s'"
    add_column :preparation_remakes, :completed_by_actor_id, :uuid
    add_column :preparation_remakes, :completion_idempotency_key, :string, limit: 200
    add_column :preparation_remakes, :completed_at, :timestamp, precision: 6
    add_foreign_key :preparation_remakes, :users,
      column: :completed_by_actor_id, on_delete: :restrict
    remove_check_constraint :preparation_remakes, name: "preparation_remakes_lifecycle_shape"
    add_check_constraint :preparation_remakes,
      <<~SQL.squish,
        (status = 'requested' AND approved_by_actor_id IS NULL AND approved_at IS NULL
          AND queued_by_actor_id IS NULL AND queued_at IS NULL
          AND completed_by_actor_id IS NULL AND completion_idempotency_key IS NULL AND completed_at IS NULL)
        OR
        (status = 'approved' AND approved_by_actor_id IS NOT NULL AND approved_at IS NOT NULL
          AND queued_by_actor_id IS NULL AND queued_at IS NULL
          AND completed_by_actor_id IS NULL AND completion_idempotency_key IS NULL AND completed_at IS NULL)
        OR
        (status IN ('queued', 'cancelled')
          AND approved_by_actor_id IS NOT NULL AND approved_at IS NOT NULL
          AND queued_by_actor_id IS NOT NULL AND queued_at IS NOT NULL
          AND completed_by_actor_id IS NULL AND completion_idempotency_key IS NULL AND completed_at IS NULL)
        OR
        (status = 'completed' AND approved_by_actor_id IS NOT NULL AND approved_at IS NOT NULL
          AND queued_by_actor_id IS NOT NULL AND queued_at IS NOT NULL
          AND completed_by_actor_id IS NOT NULL AND completion_idempotency_key IS NOT NULL
          AND completed_at IS NOT NULL)
      SQL
      name: "preparation_remakes_lifecycle_shape"
  end

  def down
    raise ActiveRecord::IrreversibleMigration, "Remake completion evidence must be retained"
  end
end
