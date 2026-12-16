class ReconcileOwnerGovernanceProposalGuard < ActiveRecord::Migration[8.1]
  def up
    replace_threshold_constraint(
      "approval_threshold >= 0 AND approval_threshold <= GREATEST(" \
        "jsonb_array_length(eligible_assignment_ids), " \
        "jsonb_array_length(legacy_eligible_assignment_evidence_ids))"
    )
    replace_proposal_guard(
      scheduled_terminal_statuses:
        "'executed', 'approved', 'rejected',\n      " \
        "'expired', 'cancelled', 'superseded'"
    )
  end

  def down
    replace_proposal_guard(
      scheduled_terminal_statuses:
        "'executed', 'approved', 'expired',\n      " \
        "'cancelled', 'superseded'"
    )
    replace_threshold_constraint(
      "approval_threshold >= 0 AND " \
        "approval_threshold <= jsonb_array_length(eligible_assignment_ids)"
    )
  end

  private

  def replace_threshold_constraint(expression)
    remove_check_constraint :owner_assignment_proposals,
      name: :owner_assignment_proposals_threshold_valid
    add_check_constraint :owner_assignment_proposals, expression,
      name: :owner_assignment_proposals_threshold_valid
  end

  def replace_proposal_guard(scheduled_terminal_statuses:)
    execute <<~SQL
      CREATE OR REPLACE FUNCTION public.platform_protect_owner_governance_proposal()
      RETURNS trigger
      LANGUAGE plpgsql
      SECURITY INVOKER
      SET search_path = pg_catalog, public
      AS $function$
      BEGIN
        IF TG_OP = 'DELETE' THEN
          RAISE EXCEPTION USING ERRCODE = 'P0001', MESSAGE = 'Owner governance proposal history cannot be deleted';
        END IF;
        IF to_jsonb(NEW) - ARRAY['status', 'resolved_at', 'execution_due_at', 'review_expires_at',
          'executed_at', 'revalidation_result', 'notification_ids', 'cancellation_reason',
          'lock_version', 'updated_at']
          IS DISTINCT FROM
          to_jsonb(OLD) - ARRAY['status', 'resolved_at', 'execution_due_at', 'review_expires_at',
          'executed_at', 'revalidation_result', 'notification_ids', 'cancellation_reason',
          'lock_version', 'updated_at'] THEN
          RAISE EXCEPTION USING ERRCODE = 'P0001', MESSAGE = 'Owner governance proposal snapshot is immutable';
        END IF;
        IF NEW.status <> OLD.status AND NOT (
          (OLD.status = 'pending' AND NEW.status IN ('awaiting_root', 'scheduled', 'under_review',
            'executed', 'approved', 'rejected', 'expired', 'cancelled', 'superseded')) OR
          (OLD.status = 'awaiting_root' AND NEW.status IN ('scheduled', 'under_review', 'executed',
            'approved', 'rejected', 'expired', 'cancelled', 'superseded')) OR
          (OLD.status = 'scheduled' AND NEW.status IN (#{scheduled_terminal_statuses})) OR
          (OLD.status = 'under_review' AND NEW.status IN ('executed', 'expired', 'rejected', 'superseded'))
        ) THEN
          RAISE EXCEPTION USING ERRCODE = 'P0001', MESSAGE = 'Invalid Owner governance proposal transition';
        END IF;
        IF NEW.lock_version <> OLD.lock_version + 1 OR NEW.updated_at <= OLD.updated_at THEN
          RAISE EXCEPTION USING ERRCODE = 'P0001', MESSAGE = 'Owner governance proposal update must advance version and time';
        END IF;
        RETURN NEW;
      END
      $function$;
    SQL
  end
end
