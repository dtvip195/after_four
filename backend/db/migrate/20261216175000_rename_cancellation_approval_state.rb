class RenameCancellationApprovalState < ActiveRecord::Migration[8.1]
  def up
    execute <<~SQL
      SET LOCAL lock_timeout = '5s';
      SET LOCAL statement_timeout = '30s';

      DROP INDEX IF EXISTS public.uq_order_cancellation_cases_active;
      ALTER TABLE public.order_cancellation_cases
        DROP CONSTRAINT IF EXISTS order_cancellation_cases_lifecycle_shape,
        DROP CONSTRAINT IF EXISTS order_cancellation_cases_status_allowed;

      UPDATE public.order_cancellation_cases
      SET status = 'awaiting_approval'
      WHERE status = 'awaiting_owner';

      ALTER TABLE public.order_cancellation_cases
        ADD CONSTRAINT order_cancellation_cases_status_allowed
          CHECK (status IN ('awaiting_approval', 'executed', 'closed')),
        ADD CONSTRAINT order_cancellation_cases_lifecycle_shape CHECK (
          (status = 'awaiting_approval' AND approved_by_actor_id IS NULL AND approved_at IS NULL
            AND executed_by_actor_id IS NULL AND executed_at IS NULL
            AND closed_by_actor_id IS NULL AND closed_at IS NULL)
          OR
          (status = 'executed' AND executed_by_actor_id IS NOT NULL AND executed_at IS NOT NULL
            AND closed_by_actor_id IS NULL AND closed_at IS NULL)
          OR
          (status = 'closed' AND executed_by_actor_id IS NOT NULL AND executed_at IS NOT NULL
            AND closed_by_actor_id IS NOT NULL AND closed_at IS NOT NULL)
        );

      CREATE UNIQUE INDEX uq_order_cancellation_cases_active
        ON public.order_cancellation_cases (order_id)
        WHERE status IN ('awaiting_approval', 'executed');
    SQL
  end

  def down
    raise ActiveRecord::IrreversibleMigration,
      "Operational approval evidence must not return to identity-role terminology"
  end
end
