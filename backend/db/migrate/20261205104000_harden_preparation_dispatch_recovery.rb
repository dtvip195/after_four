class HardenPreparationDispatchRecovery < ActiveRecord::Migration[8.1]
  LOCK_TIMEOUT = "5s"
  STATEMENT_TIMEOUT = "5min"

  def up
    execute "SET LOCAL lock_timeout = '#{LOCK_TIMEOUT}'"
    execute "SET LOCAL statement_timeout = '#{STATEMENT_TIMEOUT}'"
    execute "LOCK TABLE public.outbox_events IN SHARE ROW EXCLUSIVE MODE"
    execute "LOCK TABLE public.preparation_dispatch_attempts IN ACCESS EXCLUSIVE MODE"
    preflight_legacy_attempts!

    change_column_null :preparation_dispatch_attempts, :actor_id, true
    add_column :preparation_dispatch_attempts, :actor_type, :string,
      null: false,
      default: "human",
      limit: 16
    add_column :preparation_dispatch_attempts, :outbox_event_id, :uuid
    add_column :preparation_dispatch_attempts, :system_invocation_id, :uuid
    add_column :preparation_dispatch_attempts, :failure_classification, :string, limit: 32
    add_column :preparation_dispatch_attempts, :failure_reference, :uuid
    add_foreign_key :preparation_dispatch_attempts, :outbox_events,
      column: :outbox_event_id,
      on_delete: :restrict
    add_index :preparation_dispatch_attempts, :outbox_event_id,
      name: "index_preparation_dispatch_attempts_on_outbox_event"

    add_check_constraint :preparation_dispatch_attempts,
      "actor_type IN ('human', 'system')",
      name: "preparation_dispatch_attempts_actor_type_allowed"
    add_check_constraint :preparation_dispatch_attempts,
      <<~SQL.squish,
        (actor_type = 'human' AND actor_id IS NOT NULL
          AND system_invocation_id IS NULL AND outbox_event_id IS NULL)
        OR (actor_type = 'system' AND actor_id IS NULL
          AND system_invocation_id IS NOT NULL AND outbox_event_id IS NOT NULL)
      SQL
      name: "preparation_dispatch_attempts_actor_shape"
    add_check_constraint :preparation_dispatch_attempts,
      <<~SQL.squish,
        (status = 'started' AND completed_at IS NULL AND error_code IS NULL
          AND failure_classification IS NULL AND failure_reference IS NULL)
        OR (status = 'succeeded' AND completed_at IS NOT NULL AND error_code IS NULL
          AND failure_classification IS NULL AND failure_reference IS NULL)
        OR (status = 'failed' AND completed_at IS NOT NULL AND error_code IS NOT NULL
          AND failure_classification IN ('transient', 'unsupported', 'evidence_integrity', 'permanent')
          AND failure_reference IS NOT NULL)
      SQL
      name: "preparation_dispatch_attempts_outcome_shape"

    execute <<~SQL
      CREATE FUNCTION public.protect_preparation_dispatch_attempt_evidence()
      RETURNS trigger
      LANGUAGE plpgsql
      SET search_path = pg_catalog, public
      AS $function$
      BEGIN
        IF TG_OP = 'DELETE' THEN
          RAISE EXCEPTION 'preparation_dispatch_attempt_immutable'
            USING ERRCODE = '23514', CONSTRAINT = 'preparation_dispatch_attempt_immutable';
        END IF;
        IF OLD.status <> 'started'
           OR NEW.id IS DISTINCT FROM OLD.id
           OR NEW.preparation_dispatch_id IS DISTINCT FROM OLD.preparation_dispatch_id
           OR NEW.attempt_number IS DISTINCT FROM OLD.attempt_number
           OR NEW.idempotency_key IS DISTINCT FROM OLD.idempotency_key
           OR NEW.actor_type IS DISTINCT FROM OLD.actor_type
           OR NEW.actor_id IS DISTINCT FROM OLD.actor_id
           OR NEW.outbox_event_id IS DISTINCT FROM OLD.outbox_event_id
           OR NEW.system_invocation_id IS DISTINCT FROM OLD.system_invocation_id
           OR NEW.started_at IS DISTINCT FROM OLD.started_at
           OR NEW.created_at IS DISTINCT FROM OLD.created_at
           OR NEW.status NOT IN ('succeeded', 'failed') THEN
          RAISE EXCEPTION 'preparation_dispatch_attempt_immutable'
            USING ERRCODE = '23514', CONSTRAINT = 'preparation_dispatch_attempt_immutable';
        END IF;
        RETURN NEW;
      END;
      $function$;

      CREATE TRIGGER preparation_dispatch_attempts_protect_evidence
      BEFORE UPDATE OR DELETE ON public.preparation_dispatch_attempts
      FOR EACH ROW EXECUTE FUNCTION public.protect_preparation_dispatch_attempt_evidence();
    SQL
  end

  def down
    raise ActiveRecord::IrreversibleMigration,
      "Preparation recovery evidence and its provenance must be retained"
  end

  private

  def preflight_legacy_attempts!
    unsupported = select_value(<<~SQL).to_i
      SELECT count(*)
        FROM public.preparation_dispatch_attempts
       WHERE actor_id IS NULL
          OR started_at IS NULL
          OR status NOT IN ('started', 'succeeded', 'failed')
          OR (status = 'started' AND (completed_at IS NOT NULL OR error_code IS NOT NULL))
          OR (status = 'succeeded' AND (completed_at IS NULL OR error_code IS NOT NULL))
          OR status = 'failed'
    SQL
    return if unsupported.zero?

    raise ActiveRecord::MigrationError,
      "Preparation recovery preflight found #{unsupported} unsupported historical attempt(s); " \
      "preserve and classify them before retrying migration 20261205104000"
  end
end
