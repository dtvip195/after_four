require "set"

module Identity
  module Domain
    module Policies
      class EqualOwnerGovernancePolicy
        LEGACY_VERSION = "provisional-v1"
        VERSION = "qualified-majority-v2"
        HOUR_SECONDS = 60 * 60
        DAY_SECONDS = 24 * HOUR_SECONDS
        PROPOSAL_LIFETIME = 7 * DAY_SECONDS

        Plan = Data.define(
          :policy_version,
          :action,
          :eligible_membership_ids,
          :approval_threshold,
          :decision_rule,
          :root_countersign_required,
          :notice_period,
          :review_period,
          :proposal_lifetime
        )

        def plan(action:, active_membership_ids:, target_membership_id: nil,
          suspension_root_countersigned: false)
          action = action.to_s
          active = canonical_values(active_membership_ids)
          eligible = target_membership_id ? active.reject { |id| id == target_membership_id.to_s } : active

          attributes = case action
          when "add"
            plan_attributes(eligible:, threshold: qualified_majority(eligible.length),
              rule: "two_thirds", notice: 48 * HOUR_SECONDS)
          when "depart"
            plan_attributes(eligible: [], threshold: 0, rule: "signed_self_request",
              notice: 72 * HOUR_SECONDS)
          when "suspend"
            plan_attributes(eligible:, threshold: simple_majority(eligible.length),
              rule: "simple_majority", notice: 24 * HOUR_SECONDS)
          when "emergency_suspend"
            plan_attributes(eligible:, threshold: simple_majority(eligible.length),
              rule: "emergency_majority_review", root: true, review: 72 * HOUR_SECONDS)
          when "remove"
            plan_attributes(eligible:, threshold: qualified_majority(eligible.length),
              rule: "two_thirds", root: true, notice: 72 * HOUR_SECONDS)
          when "restore"
            plan_attributes(eligible:, threshold: simple_majority(eligible.length),
              rule: "simple_majority", root: suspension_root_countersigned)
          else
            raise ArgumentError, "unsupported Owner governance action"
          end

          Plan.new(policy_version: VERSION, action:, proposal_lifetime: PROPOSAL_LIFETIME,
            **attributes)
        end

        def decision(policy_version: VERSION, action: nil, eligible_membership_ids:,
          approving_membership_ids:, rejecting_membership_ids:, root_decision: nil,
          root_approved: nil, root_required:, approval_threshold: nil)
          root_decision ||= "approve" if root_approved
          eligible = canonical_set(eligible_membership_ids)
          approvals = canonical_set(approving_membership_ids) & eligible
          rejections = canonical_set(rejecting_membership_ids) & eligible

          return legacy_decision(eligible:, approvals:, rejections:, root_decision:,
            root_required:) if policy_version == LEGACY_VERSION
          raise ArgumentError, "unsupported Owner governance policy version" unless policy_version == VERSION

          return :rejected if root_decision == "reject"

          threshold = Integer(approval_threshold)
          raise ArgumentError, "invalid Owner governance approval threshold" if threshold.negative? || threshold > eligible.length

          undecided_count = eligible.length - approvals.length - rejections.length
          threshold_met = approvals.length >= threshold
          return :rejected if !threshold_met && approvals.length + undecided_count < threshold

          if action.to_s == "emergency_suspend"
            return :awaiting_root unless root_decision == "approve"
            return :approved if threshold_met
            return :emergency_containment if approvals.any?

            return :pending
          end

          return :pending unless threshold_met
          return :awaiting_root if root_required && root_decision != "approve"

          :approved
        end

        private

        def plan_attributes(eligible:, threshold:, rule:, root: false, notice: 0,
          review: nil)
          {
            eligible_membership_ids: eligible.freeze,
            approval_threshold: threshold,
            decision_rule: rule,
            root_countersign_required: root,
            notice_period: notice,
            review_period: review
          }
        end

        def legacy_decision(eligible:, approvals:, rejections:, root_decision:, root_required:)
          return :rejected unless rejections.empty?
          return :rejected if root_decision == "reject"
          return :pending unless approvals == eligible
          return :awaiting_root if root_required && root_decision != "approve"

          :approved
        end

        def qualified_majority(count)
          ((2 * count) + 2) / 3
        end

        def simple_majority(count)
          (count / 2) + 1
        end

        def canonical_values(values)
          Array(values).map(&:to_s).reject(&:empty?).uniq.sort
        end

        def canonical_set(values)
          canonical_values(values).to_set
        end
      end
    end
  end
end
