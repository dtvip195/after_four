class ActivateQualifiedMajorityOwnerGovernance < ActiveRecord::Migration[8.1]
  V2_RULES = {
    "policy_version" => "qualified-majority-v2",
    "equal_owner_authority" => true,
    "non_response" => "abstention",
    "proposal_expiry_hours" => 168,
    "actions" => {
      "add" => { "threshold" => "ceil(2n/3)", "notice_hours" => 48 },
      "depart" => { "threshold" => "signed_self_request", "notice_hours" => 72 },
      "suspend" => { "threshold" => "floor(n/2)+1", "notice_hours" => 24 },
      "emergency_suspend" => {
        "initial_threshold" => "root_containment_then_owner_review",
        "review_threshold" => "floor(n/2)+1",
        "review_hours" => 72
      },
      "remove" => {
        "threshold" => "ceil(2n/3)", "root_countersign" => true, "notice_hours" => 72
      },
      "restore" => {
        "threshold" => "floor(n/2)+1",
        "root_countersign_if_root_suspended" => true,
        "notice_hours" => 0
      }
    },
    "protect_final_active_owner" => true,
    "root_is_owner" => false
  }.freeze

  V1_RULES = {
    "policy_version" => "provisional-v1",
    "addition_threshold" => "unanimous_active_owners",
    "removal_threshold" => "unanimous_non_target_owners",
    "root_countersign_removal" => true,
    "protect_final_active_owner" => true
  }.freeze

  def up
    extend_policy_evidence
    extend_proposal_evidence
    extend_decision_evidence
    extend_membership_suspension_evidence
    replace_constraints_and_indexes
    activate_v2
    install_governance_guards
    strengthen_decision_guard
  end

  def down
    raise ActiveRecord::IrreversibleMigration,
      "Owner governance policy activation and historical evidence cannot be rolled back safely"
  end

  private

  def extend_policy_evidence
    add_column :owner_governance_policies, :rules, :jsonb, null: false, default: {}
    execute <<~SQL
      UPDATE public.owner_governance_policies
      SET rules = #{connection.quote(V1_RULES.to_json)}::jsonb
      WHERE version = 'provisional-v1';
    SQL
    add_check_constraint :owner_governance_policies,
      "jsonb_typeof(rules) = 'object' AND rules <> '{}'::jsonb",
      name: "owner_governance_policy_rules_object"
  end

  def extend_proposal_evidence
    add_column :owner_membership_proposals, :policy_version, :string, limit: 32
    add_column :owner_membership_proposals, :approval_threshold, :integer
    add_column :owner_membership_proposals, :decision_rule, :string, limit: 48
    add_column :owner_membership_proposals, :notice_ends_at, :datetime
    add_column :owner_membership_proposals, :execution_due_at, :datetime
    add_column :owner_membership_proposals, :review_expires_at, :datetime
    add_column :owner_membership_proposals, :executed_at, :datetime
    add_column :owner_membership_proposals, :correlation_id, :uuid
    add_column :owner_membership_proposals, :revalidation_result, :jsonb, null: false, default: {}
    add_column :owner_membership_proposals, :notification_ids, :jsonb, null: false, default: []
    add_column :owner_membership_proposals, :cancellation_reason, :text
    add_column :owner_membership_proposals, :lock_version, :integer, null: false, default: 0

    execute <<~SQL
      UPDATE public.owner_membership_proposals AS proposal
      SET policy_version = policy.version,
          approval_threshold = jsonb_array_length(proposal.eligible_membership_ids),
          decision_rule = 'unanimous',
          correlation_id = gen_random_uuid(),
          executed_at = CASE WHEN proposal.status = 'approved' THEN proposal.resolved_at END,
          revalidation_result = CASE
            WHEN proposal.status = 'approved' THEN '{"result":"legacy_execution_recorded"}'::jsonb
            ELSE '{}'::jsonb
          END
      FROM public.owner_governance_policies AS policy
      WHERE policy.id = proposal.governance_policy_id;
    SQL

    change_column_null :owner_membership_proposals, :policy_version, false
    change_column_null :owner_membership_proposals, :approval_threshold, false
    change_column_null :owner_membership_proposals, :decision_rule, false
    change_column_null :owner_membership_proposals, :correlation_id, false
    add_index :owner_membership_proposals, :correlation_id, unique: true,
      name: "uq_owner_membership_proposals_correlation"
    add_index :owner_membership_proposals, :execution_due_at,
      where: "status = 'scheduled'", name: "ix_owner_governance_scheduled"
    add_index :owner_membership_proposals, :review_expires_at,
      where: "status = 'under_review'", name: "ix_owner_governance_review_due"
    add_check_constraint :owner_membership_proposals,
      "approval_threshold >= 0 AND approval_threshold <= jsonb_array_length(eligible_membership_ids)",
      name: "owner_membership_proposals_threshold_valid"
    add_check_constraint :owner_membership_proposals,
      "jsonb_typeof(revalidation_result) = 'object' AND jsonb_typeof(notification_ids) = 'array'",
      name: "owner_membership_proposals_evidence_shapes"
    add_check_constraint :owner_membership_proposals,
      "notice_ends_at IS NULL OR notice_ends_at <= expires_at",
      name: "owner_membership_proposals_notice_before_expiry"
    add_check_constraint :owner_membership_proposals,
      "execution_due_at IS NULL OR execution_due_at <= expires_at",
      name: "owner_membership_proposals_execution_before_expiry"
  end

  def extend_decision_evidence
    add_column :owner_membership_decisions, :authentication_session_id, :uuid
    add_column :owner_membership_decisions, :assurance_level, :string,
      null: false, default: "legacy_unrecorded", limit: 32
    add_check_constraint :owner_membership_decisions,
      "assurance_level IN ('legacy_unrecorded', 'owner_session', 'root_step_up')",
      name: "owner_membership_decisions_assurance_allowed"
    add_check_constraint :owner_membership_decisions,
      "(assurance_level = 'legacy_unrecorded') OR authentication_session_id IS NOT NULL",
      name: "owner_membership_decisions_session_evidence"
  end

  def extend_membership_suspension_evidence
    add_column :brand_owner_memberships, :suspension_proposal_id, :uuid
    add_column :brand_owner_memberships, :suspended_at, :datetime
    add_foreign_key :brand_owner_memberships, :owner_membership_proposals,
      column: :suspension_proposal_id,
      name: "fk_brand_owner_memberships_suspension_proposal",
      on_delete: :restrict
    execute <<~SQL
      UPDATE public.brand_owner_memberships
      SET suspended_at = updated_at
      WHERE status = 'suspended' AND suspended_at IS NULL;
    SQL
    add_check_constraint :brand_owner_memberships,
      "status <> 'suspended' OR suspended_at IS NOT NULL",
      name: "brand_owner_memberships_suspension_evidence"
  end

  def replace_constraints_and_indexes
    remove_check_constraint :owner_membership_proposals,
      name: "owner_membership_proposals_action"
    add_check_constraint :owner_membership_proposals,
      "action IN ('add', 'depart', 'suspend', 'emergency_suspend', 'remove', 'restore')",
      name: "owner_membership_proposals_action"

    remove_check_constraint :owner_membership_proposals,
      name: "owner_membership_proposals_status"
    add_check_constraint :owner_membership_proposals,
      "status IN ('pending', 'awaiting_root', 'scheduled', 'under_review', 'executed', " \
      "'approved', 'rejected', 'expired', 'cancelled', 'superseded')",
      name: "owner_membership_proposals_status"

    remove_index :owner_governance_policies, name: "uq_owner_governance_current_provisional"
    add_index :owner_governance_policies, :status, unique: true,
      where: "status = 'approved'", name: "uq_owner_governance_current_approved"
    add_index :owner_membership_proposals, [ :brand_id, :target_owner_identity_id ],
      unique: true,
      where: "status IN ('pending', 'awaiting_root', 'scheduled', 'under_review')",
      name: "uq_owner_governance_active_target"
  end

  def activate_v2
    now = connection.quote(Time.current)
    execute <<~SQL
      UPDATE public.owner_governance_policies
      SET status = 'retired', retired_at = #{now}, updated_at = #{now}
      WHERE version = 'provisional-v1' AND status <> 'retired';

      INSERT INTO public.owner_governance_policies (
        id, version, status, addition_rule, removal_rule,
        root_countersign_removal, protect_final_active_owner,
        rules, effective_from, created_at, updated_at
      ) VALUES (
        gen_random_uuid(), 'qualified-majority-v2', 'approved',
        'two_thirds_active_owners', 'two_thirds_non_target_owners',
        TRUE, TRUE, #{connection.quote(V2_RULES.to_json)}::jsonb,
        #{now}, #{now}, #{now}
      )
      ON CONFLICT (version) DO NOTHING;
    SQL
  end

  def install_governance_guards
    execute <<~SQL
      CREATE FUNCTION public.platform_protect_owner_governance_policy()
      RETURNS trigger
      LANGUAGE plpgsql
      SECURITY INVOKER
      SET search_path = pg_catalog, public
      AS $function$
      BEGIN
        IF TG_OP = 'DELETE' THEN
          RAISE EXCEPTION USING ERRCODE = 'P0001', MESSAGE = 'Owner governance policy history cannot be deleted';
        END IF;
        IF to_jsonb(NEW) - ARRAY['status', 'retired_at', 'updated_at']
          IS DISTINCT FROM to_jsonb(OLD) - ARRAY['status', 'retired_at', 'updated_at'] THEN
          RAISE EXCEPTION USING ERRCODE = 'P0001', MESSAGE = 'Owner governance policy rules are immutable';
        END IF;
        IF OLD.status = 'retired' OR (OLD.status = 'approved' AND NEW.status <> 'retired') THEN
          RAISE EXCEPTION USING ERRCODE = 'P0001', MESSAGE = 'Invalid Owner governance policy transition';
        END IF;
        RETURN NEW;
      END
      $function$;

      CREATE TRIGGER owner_governance_policies_protect_history
      BEFORE UPDATE OR DELETE ON public.owner_governance_policies
      FOR EACH ROW EXECUTE FUNCTION public.platform_protect_owner_governance_policy();

      CREATE FUNCTION public.platform_protect_owner_governance_proposal()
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
          (OLD.status = 'scheduled' AND NEW.status IN ('executed', 'approved', 'expired',
            'cancelled', 'superseded')) OR
          (OLD.status = 'under_review' AND NEW.status IN ('executed', 'expired', 'superseded'))
        ) THEN
          RAISE EXCEPTION USING ERRCODE = 'P0001', MESSAGE = 'Invalid Owner governance proposal transition';
        END IF;
        IF NEW.lock_version <> OLD.lock_version + 1 OR NEW.updated_at <= OLD.updated_at THEN
          RAISE EXCEPTION USING ERRCODE = 'P0001', MESSAGE = 'Owner governance proposal update must advance version and time';
        END IF;
        RETURN NEW;
      END
      $function$;

      CREATE TRIGGER owner_membership_proposals_protect_history
      BEFORE UPDATE OR DELETE ON public.owner_membership_proposals
      FOR EACH ROW EXECUTE FUNCTION public.platform_protect_owner_governance_proposal();

      CREATE TRIGGER owner_membership_proposals_reject_truncate
      BEFORE TRUNCATE ON public.owner_membership_proposals
      FOR EACH STATEMENT EXECUTE FUNCTION public.platform_protect_immutable_history();

      CREATE OR REPLACE FUNCTION public.platform_protect_brand_owner_membership()
      RETURNS trigger
      LANGUAGE plpgsql
      SECURITY INVOKER
      SET search_path = pg_catalog, public
      AS $function$
      DECLARE
        v_other_active integer;
      BEGIN
        IF TG_OP = 'DELETE' THEN
          RAISE EXCEPTION USING ERRCODE = 'P0001', MESSAGE = 'Brand Owner Membership history cannot be deleted';
        END IF;

        IF to_jsonb(NEW) - ARRAY['status', 'effective_from', 'ended_at', 'end_reason',
          'suspension_proposal_id', 'suspended_at', 'transition_actor_type', 'transition_actor_id',
          'lock_version', 'updated_at']
          IS DISTINCT FROM
          to_jsonb(OLD) - ARRAY['status', 'effective_from', 'ended_at', 'end_reason',
          'suspension_proposal_id', 'suspended_at', 'transition_actor_type', 'transition_actor_id',
          'lock_version', 'updated_at'] THEN
          RAISE EXCEPTION USING ERRCODE = 'P0001', MESSAGE = 'Brand Owner Membership identity and history are immutable';
        END IF;

        IF OLD.status IN ('departed', 'revoked')
          OR (OLD.status = 'invited' AND NEW.status NOT IN ('active', 'revoked'))
          OR (OLD.status = 'active' AND NEW.status NOT IN ('suspended', 'departed', 'revoked'))
          OR (OLD.status = 'suspended' AND NEW.status NOT IN ('active', 'revoked')) THEN
          RAISE EXCEPTION USING ERRCODE = 'P0001', MESSAGE = 'Invalid Brand Owner Membership lifecycle transition';
        END IF;

        IF OLD.status = 'active' AND NEW.status <> 'active' THEN
          PERFORM 1 FROM public.brands WHERE id = OLD.brand_id FOR UPDATE;
          SELECT COUNT(*) INTO v_other_active FROM public.brand_owner_memberships
          WHERE brand_id = OLD.brand_id AND id <> OLD.id AND status = 'active';
          IF v_other_active = 0 THEN
            RAISE EXCEPTION USING ERRCODE = '23514', MESSAGE = 'A Brand must retain a final active Owner';
          END IF;
        END IF;

        IF NEW.lock_version <> OLD.lock_version + 1 OR NEW.updated_at <= OLD.updated_at THEN
          RAISE EXCEPTION USING ERRCODE = 'P0001', MESSAGE = 'Brand Owner Membership transition must advance version and time';
        END IF;
        RETURN NEW;
      END
      $function$;
    SQL
  end

  def strengthen_decision_guard
    execute <<~SQL
      CREATE OR REPLACE FUNCTION public.platform_validate_owner_decision()
      RETURNS trigger
      LANGUAGE plpgsql
      SECURITY INVOKER
      SET search_path = pg_catalog, public
      AS $function$
      DECLARE
        v_target_identity uuid;
        v_decider_identity uuid;
        v_brand_id uuid;
        v_decider_brand uuid;
        v_decider_status text;
        v_proposal_status text;
        v_root_required boolean;
        v_eligible jsonb;
      BEGIN
        SELECT target_owner_identity_id, brand_id, status,
          root_countersign_required, eligible_membership_ids
        INTO v_target_identity, v_brand_id, v_proposal_status,
          v_root_required, v_eligible
        FROM public.owner_membership_proposals
        WHERE id = NEW.proposal_id;

        IF NEW.decider_type = 'brand_owner' THEN
          IF NEW.decider_membership_id IS NULL
            OR NEW.assurance_level <> 'owner_session'
            OR v_proposal_status NOT IN ('pending', 'awaiting_root', 'under_review')
            OR NOT (v_eligible ? NEW.decider_membership_id::text) THEN
            RAISE EXCEPTION USING ERRCODE = '23514', MESSAGE = 'Owner decision lacks eligible proposal evidence';
          END IF;

          SELECT owner_identity_id, brand_id, status
          INTO v_decider_identity, v_decider_brand, v_decider_status
          FROM public.brand_owner_memberships
          WHERE id = NEW.decider_membership_id;

          IF v_decider_identity = v_target_identity
            OR v_decider_brand <> v_brand_id
            OR v_decider_status <> 'active'
            OR NEW.decider_id <> v_decider_identity THEN
            RAISE EXCEPTION USING ERRCODE = '23514', MESSAGE = 'Owner decision scope or self-approval is invalid';
          END IF;
        ELSIF NEW.decider_membership_id IS NOT NULL
          OR NEW.assurance_level <> 'root_step_up'
          OR NOT v_root_required
          OR v_proposal_status <> 'awaiting_root' THEN
          RAISE EXCEPTION USING ERRCODE = '23514', MESSAGE = 'Root countersign scope or assurance is invalid';
        END IF;
        RETURN NEW;
      END
      $function$;
    SQL
  end
end
