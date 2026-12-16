module Identity
  module Application
    module Contracts
      module OwnerGovernanceSnapshot
        Policy = Data.define(
          :id,
          :version,
          :status,
          :addition_rule,
          :removal_rule,
          :root_countersign_removal,
          :protect_final_active_owner,
          :rules,
          :effective_from
        )

        Proposal = Data.define(
          :id,
          :brand_id,
          :governance_policy_id,
          :policy_version,
          :target_owner_identity_id,
          :target_assignment_id,
          :action,
          :status,
          :eligible_assignment_ids,
          :approval_threshold,
          :decision_rule,
          :root_countersign_required,
          :proposed_by_type,
          :proposed_by_id,
          :reason,
          :correlation_id,
          :notice_ends_at,
          :execution_due_at,
          :review_expires_at,
          :expires_at,
          :resolved_at,
          :executed_at,
          :notification_ids,
          :revalidation_result
        )

        Decision = Data.define(
          :decider_type,
          :decider_id,
          :decider_assignment_id,
          :decision,
          :reason,
          :authentication_session_id,
          :assurance_level,
          :decided_at
        )

        Assignment = Data.define(
          :id,
          :brand_id,
          :owner_identity_id,
          :status,
          :suspension_proposal_id,
          :assigned_by_type,
          :assigned_by_id
        )

        Owner = Data.define(:id, :email, :status)

        Invitation = Data.define(
          :id,
          :brand_id,
          :owner_identity_id,
          :email,
          :status,
          :expires_at,
          :created_at
        )

        Transition = Data.define(:delivery_token, :invitation)
      end
    end
  end
end
