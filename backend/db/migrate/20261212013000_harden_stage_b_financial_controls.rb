class HardenStageBFinancialControls < ActiveRecord::Migration[8.1]
  def up
    execute "SET LOCAL lock_timeout = '5s'"
    execute "SET LOCAL statement_timeout = '30s'"

    create_beneficiary_contexts!
    create_history_guard!
    create_beneficiary_binding_function!
    create_actor_separation_guards!
    create_cash_refund_custody_guard!
  end

  def down
    raise ActiveRecord::IrreversibleMigration,
      "Stage B financial authority and evidence controls must not be weakened"
  end

  private

  def create_beneficiary_contexts!
    create_table :payment_reconciliation_beneficiary_contexts,
      id: false, primary_key: :payment_reconciliation_evidence_id do |table|
      table.uuid :payment_reconciliation_evidence_id, null: false, primary_key: true
      table.references :organization, null: false, type: :uuid,
        foreign_key: { on_delete: :restrict }
      table.references :branch, null: false, type: :uuid,
        foreign_key: { on_delete: :restrict }
      table.uuid :recorded_by_actor_id, null: false
      table.integer :configuration_version, null: false
      table.string :configuration_digest, null: false, limit: 64
      table.timestamp :created_at, null: false, precision: 6
    end
    add_foreign_key :payment_reconciliation_beneficiary_contexts,
      :payment_reconciliation_evidence,
      column: :payment_reconciliation_evidence_id,
      on_delete: :restrict,
      name: "fk_payment_beneficiary_context_evidence"
    add_foreign_key :payment_reconciliation_beneficiary_contexts, :users,
      column: :recorded_by_actor_id, on_delete: :restrict
    add_check_constraint :payment_reconciliation_beneficiary_contexts,
      "configuration_version > 0",
      name: "payment_beneficiary_context_version_positive"
    add_check_constraint :payment_reconciliation_beneficiary_contexts,
      "configuration_digest ~ '^[0-9a-f]{64}$'",
      name: "payment_beneficiary_context_digest_valid"
    execute "REVOKE ALL ON TABLE public.payment_reconciliation_beneficiary_contexts FROM PUBLIC"
  end

  def create_history_guard!
    execute <<~SQL
      CREATE FUNCTION public.protect_stage_b_financial_control_history()
      RETURNS trigger
      LANGUAGE plpgsql
      SET search_path = pg_catalog, pg_temp
      AS $function$
      BEGIN
        RAISE EXCEPTION 'Stage B financial control history is immutable'
          USING ERRCODE = '23514';
      END;
      $function$;

      CREATE TRIGGER payment_reconciliation_beneficiary_contexts_immutable
        BEFORE UPDATE OR DELETE ON public.payment_reconciliation_beneficiary_contexts
        FOR EACH ROW EXECUTE FUNCTION public.protect_stage_b_financial_control_history();
    SQL
  end

  def create_beneficiary_binding_function!
    execute <<~SQL
      CREATE FUNCTION public.payment_bind_reconciliation_beneficiary_context(
        p_session_secret varchar, p_actor_id uuid, p_organization_id uuid,
        p_branch_id uuid, p_session_id uuid, p_correlation_id uuid,
        p_capability varchar, p_authority_kind varchar,
        p_role_assignment_reference uuid, p_employee_reference uuid,
        p_assurance_reference uuid, p_authorized_at timestamptz,
        p_evidence_id uuid, p_configuration_version integer,
        p_configuration_digest varchar, p_now timestamptz
      ) RETURNS TABLE(
        configuration_version integer, configuration_digest varchar, replayed boolean
      )
      LANGUAGE plpgsql VOLATILE SECURITY DEFINER
      SET search_path = pg_catalog, pg_temp
      AS $function$
      DECLARE
        v_evidence public.payment_reconciliation_evidence%ROWTYPE;
        v_existing public.payment_reconciliation_beneficiary_contexts%ROWTYPE;
      BEGIN
        IF p_capability <> 'pos.payments.bank.observe'
           OR NOT public.payment_financial_authority_is_current(
             p_session_secret, p_actor_id, p_organization_id, p_branch_id,
             p_session_id, p_correlation_id, p_capability, p_authority_kind,
             p_role_assignment_reference, p_employee_reference, p_assurance_reference,
             p_authorized_at
           ) THEN
          RAISE EXCEPTION 'Bank beneficiary context authority is invalid'
            USING ERRCODE = '42501';
        END IF;

        SELECT * INTO STRICT v_evidence
          FROM public.payment_reconciliation_evidence AS evidence
         WHERE evidence.id = p_evidence_id
           AND evidence.organization_id = p_organization_id
           AND evidence.branch_id = p_branch_id
           AND evidence.recorded_by_actor_id = p_actor_id
           AND evidence.source_type = 'bank_observation'
         FOR SHARE;

        IF p_configuration_version <= 0
           OR p_configuration_digest !~ '^[0-9a-f]{64}$' THEN
          RAISE EXCEPTION 'Bank beneficiary context is invalid'
            USING ERRCODE = '23514';
        END IF;

        SELECT * INTO v_existing
          FROM public.payment_reconciliation_beneficiary_contexts AS contexts
         WHERE contexts.payment_reconciliation_evidence_id = p_evidence_id;
        IF FOUND THEN
          IF v_existing.organization_id <> p_organization_id
             OR v_existing.branch_id <> p_branch_id
             OR v_existing.recorded_by_actor_id <> p_actor_id
             OR v_existing.configuration_version <> p_configuration_version
             OR v_existing.configuration_digest <> p_configuration_digest THEN
            RAISE EXCEPTION 'Bank beneficiary context conflict'
              USING ERRCODE = '23505';
          END IF;
          RETURN QUERY SELECT v_existing.configuration_version,
            v_existing.configuration_digest, true;
          RETURN;
        END IF;

        INSERT INTO public.payment_reconciliation_beneficiary_contexts (
          payment_reconciliation_evidence_id, organization_id, branch_id,
          recorded_by_actor_id, configuration_version, configuration_digest, created_at
        ) VALUES (
          p_evidence_id, p_organization_id, p_branch_id, p_actor_id,
          p_configuration_version, p_configuration_digest, p_now
        );
        RETURN QUERY SELECT p_configuration_version, p_configuration_digest, false;
      EXCEPTION WHEN no_data_found OR too_many_rows THEN
        RAISE EXCEPTION 'One exact bank observation is required'
          USING ERRCODE = '42501';
      END;
      $function$;
      REVOKE ALL ON FUNCTION public.payment_bind_reconciliation_beneficiary_context(
        varchar, uuid, uuid, uuid, uuid, uuid, varchar, varchar, uuid, uuid, uuid,
        timestamptz, uuid, integer, varchar, timestamptz
      ) FROM PUBLIC;
    SQL
  end

  def create_actor_separation_guards!
    execute <<~SQL
      CREATE FUNCTION public.enforce_bank_observer_reviewer_separation()
      RETURNS trigger
      LANGUAGE plpgsql
      SET search_path = pg_catalog, pg_temp
      AS $function$
      BEGIN
        IF NEW.decision = 'approved' AND EXISTS (
          SELECT 1 FROM public.payment_reconciliation_evidence AS evidence
           WHERE evidence.id = NEW.evidence_id
             AND evidence.source_type = 'bank_observation'
             AND evidence.recorded_by_actor_id = NEW.actor_id
        ) THEN
          RAISE EXCEPTION 'Bank observer and reconciliation reviewer must be different actors'
            USING ERRCODE = '23514';
        END IF;
        RETURN NEW;
      END;
      $function$;

      CREATE TRIGGER payment_reconciliation_reviewer_separation
        BEFORE INSERT ON public.payment_reconciliation_decisions
        FOR EACH ROW EXECUTE FUNCTION public.enforce_bank_observer_reviewer_separation();

      CREATE FUNCTION public.enforce_refund_approver_executor_separation()
      RETURNS trigger
      LANGUAGE plpgsql
      SET search_path = pg_catalog, pg_temp
      AS $function$
      BEGIN
        IF EXISTS (
          SELECT 1 FROM public.payment_refund_approvals AS approvals
           WHERE approvals.payment_refund_id = NEW.payment_refund_id
             AND approvals.actor_id = NEW.actor_id
        ) THEN
          RAISE EXCEPTION 'Refund approver and executor must be different actors'
            USING ERRCODE = '23514';
        END IF;
        RETURN NEW;
      END;
      $function$;

      CREATE TRIGGER payment_refund_executor_separation
        BEFORE INSERT ON public.payment_refund_execution_attempts
        FOR EACH ROW EXECUTE FUNCTION public.enforce_refund_approver_executor_separation();
    SQL
  end

  def create_cash_refund_custody_guard!
    execute <<~SQL
      CREATE FUNCTION public.enforce_cash_refund_custody()
      RETURNS trigger
      LANGUAGE plpgsql
      SET search_path = pg_catalog, pg_temp
      AS $function$
      BEGIN
        IF NEW.movement_type = 'cash_refund'
           AND NOT EXISTS (
             SELECT 1 FROM public.cash_sessions AS sessions
              WHERE sessions.id = NEW.cash_session_id
                AND sessions.status = 'open'
                AND sessions.custodian_actor_id = NEW.actor_id
           )
           AND NOT EXISTS (
             SELECT 1 FROM public.payment_refund_execution_attempts AS attempts
              WHERE attempts.id = NEW.source_id
                AND NEW.source_type = 'refund_execution'
                AND attempts.actor_id = NEW.actor_id
                AND attempts.authority_kind = 'owner'
           ) THEN
          RAISE EXCEPTION 'Cash Refund executor must be custodian or Owner recovery actor'
            USING ERRCODE = '23514';
        END IF;
        RETURN NEW;
      END;
      $function$;

      CREATE TRIGGER cash_refund_custody_required
        BEFORE INSERT ON public.cash_movements
        FOR EACH ROW EXECUTE FUNCTION public.enforce_cash_refund_custody();
    SQL
  end
end
