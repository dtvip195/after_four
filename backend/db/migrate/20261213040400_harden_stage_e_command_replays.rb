class HardenStageECommandReplays < ActiveRecord::Migration[8.1]
  def up
    execute "SET LOCAL lock_timeout = '5s'"
    execute "SET LOCAL statement_timeout = '60s'"

    add_replay_key!(:customer_privacy_cases, "uq_customer_privacy_cases_request")
    add_replay_key!(:loyalty_adjustment_requests, "uq_loyalty_adjustment_requests_request")
  end

  def down
    raise ActiveRecord::IrreversibleMigration,
      "Stage E command replay identity is retained with Customer and Loyalty evidence"
  end

  private

  def add_replay_key!(table, index_name)
    add_column table, :idempotency_key, :string, limit: 200
    execute <<~SQL
      UPDATE public.#{table}
         SET idempotency_key = 'retained-' || id::text
       WHERE idempotency_key IS NULL
    SQL
    change_column_null table, :idempotency_key, false
    add_index table, [ :organization_id, :idempotency_key ], unique: true, name: index_name
  end
end
