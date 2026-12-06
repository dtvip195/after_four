require "digest"
require "securerandom"

module Identity
  module Infrastructure
    module Persistence
      class ActiveRecordOwnerGovernanceRepository
        include Application::Ports::OwnerGovernanceRepository

        Snapshot = Application::Contracts::OwnerGovernanceSnapshot

        def transaction(&block)
          OwnerMembershipProposalRecord.transaction(&block)
        end

        def due_proposal_ids(now:, statuses:, limit:)
          OwnerMembershipProposalRecord.where(status: statuses)
            .where(
              "expires_at <= :now OR execution_due_at <= :now OR review_expires_at <= :now",
              now:
            ).order(:expires_at, :id).limit(limit).pluck(:id)
        end

        def proposal(id:, lock: false)
          scope = lock ? OwnerMembershipProposalRecord.lock : OwnerMembershipProposalRecord
          record = scope.find_by(id:)
          record && proposal_snapshot(record)
        end

        def list_proposals(brand_id: nil, limit: 200)
          scope = OwnerMembershipProposalRecord.order(created_at: :desc)
          scope = scope.where(brand_id:) if brand_id
          scope.limit(limit).map { |record| proposal_snapshot(record) }
        end

        def update_proposal(id:, attributes:)
          record = OwnerMembershipProposalRecord.find(id)
          requested_time = attributes[:updated_at] || Time.current
          monotonic_time = [ requested_time, record.updated_at + Rational(1, 1_000_000) ].max
          record.update!(attributes.merge(updated_at: monotonic_time))
          proposal_snapshot(record)
        end

        def create_proposal(attributes:)
          proposal_snapshot(OwnerMembershipProposalRecord.create!(attributes))
        end

        def owner_decisions(proposal_id:, decision:)
          OwnerMembershipDecisionRecord.where(
            proposal_id:,
            decider_type: "brand_owner",
            decision:
          ).pluck(:decider_membership_id)
        end

        def root_decision(proposal_id:)
          OwnerMembershipDecisionRecord.where(
            proposal_id:,
            decider_type: "platform_root"
          ).pick(:decision)
        end

        def decisions(proposal_id:)
          OwnerMembershipDecisionRecord.where(proposal_id:).order(:decided_at).map do |record|
            decision_snapshot(record)
          end
        end

        def create_decision(attributes:)
          decision_snapshot(OwnerMembershipDecisionRecord.create!(attributes))
        end

        def policy(id:)
          record = OwnerGovernancePolicyRecord.find_by(id:)
          record && policy_snapshot(record)
        end

        def current_policy(version:, status:)
          record = OwnerGovernancePolicyRecord.find_by(version:, status:)
          record && policy_snapshot(record)
        end

        def memberships(ids:, lock: false)
          scope = BrandOwnerMembershipRecord.where(id: ids).order(:id)
          scope = scope.lock if lock
          scope.map { |record| membership_snapshot(record) }
        end

        def membership(id:, brand_id: nil, statuses: nil, suspension_proposal_id: nil, lock: false)
          scope = lock ? BrandOwnerMembershipRecord.lock : BrandOwnerMembershipRecord
          scope = scope.where(id:)
          scope = scope.where(brand_id:) if brand_id
          scope = scope.where(status: statuses) if statuses
          scope = scope.where(suspension_proposal_id:) if suspension_proposal_id
          record = scope.first
          record && membership_snapshot(record)
        end

        def active_membership_count(brand_id:)
          BrandOwnerMembershipRecord.where(brand_id:, status: "active").count
        end

        def owners(ids:, lock: false)
          scope = OwnerIdentityRecord.where(id: ids).order(:id)
          scope = scope.lock if lock
          scope.map { |record| owner_snapshot(record) }
        end

        def owner(id:, lock: false)
          scope = lock ? OwnerIdentityRecord.lock : OwnerIdentityRecord
          record = scope.find_by(id:)
          record && owner_snapshot(record)
        end

        def membership_exists?(brand_id:, owner_identity_id:, statuses:)
          BrandOwnerMembershipRecord.where(
            brand_id:,
            owner_identity_id:,
            status: statuses
          ).exists?
        end

        def execute_transition(proposal:, now:)
          case proposal.action
          when "add"
            issue_owner_invitation(proposal, now:)
          when "suspend", "emergency_suspend"
            target = BrandOwnerMembershipRecord.lock.find(proposal.target_membership_id)
            target.update!(
              status: "suspended",
              suspended_at: now,
              suspension_proposal_id: proposal.id,
              transition_actor_type: "brand_owner",
              transition_actor_id: proposal.proposed_by_id
            )
            revoke_owner_access(target.owner_identity, reason: "owner_membership_suspended", now:)
            empty_transition
          when "restore"
            BrandOwnerMembershipRecord.lock.find(proposal.target_membership_id).update!(
              status: "active",
              transition_actor_type: "brand_owner",
              transition_actor_id: proposal.proposed_by_id
            )
            empty_transition
          when "remove", "depart"
            end_membership(proposal, now:)
            empty_transition
          else
            raise ArgumentError, "unsupported Owner governance action"
          end
        end

        def restore_emergency_membership(proposal:, now:)
          target = BrandOwnerMembershipRecord.lock.find_by(
            id: proposal.target_membership_id,
            status: "suspended",
            suspension_proposal_id: proposal.id
          )
          return false unless target

          target.update!(
            status: "active",
            transition_actor_type: "system",
            transition_actor_id: proposal.id,
            updated_at: now
          )
          true
        end

        def participants(proposal:)
          membership_ids = proposal.eligible_membership_ids.dup
          membership_ids << proposal.target_membership_id if proposal.target_membership_id
          owner_ids = BrandOwnerMembershipRecord.where(id: membership_ids.compact.uniq)
            .pluck(:owner_identity_id)
          owner_ids << proposal.target_owner_identity_id
          owners(ids: owner_ids.compact.uniq)
        end

        def append_notification_ids(proposal_id:, notification_ids:)
          record = OwnerMembershipProposalRecord.lock.find(proposal_id)
          combined = (record.notification_ids + Array(notification_ids).compact.map(&:to_s)).uniq
          unless combined == record.notification_ids
            monotonic_time = [ Time.current, record.updated_at + Rational(1, 1_000_000) ].max
            record.update!(notification_ids: combined, updated_at: monotonic_time)
          end
          proposal_snapshot(record)
        end

        private

        def issue_owner_invitation(proposal, now:)
          token = SecureRandom.urlsafe_base64(32)
          owner = OwnerIdentityRecord.find(proposal.target_owner_identity_id)
          predecessor = BrandOwnerMembershipRecord.where(
            brand_id: proposal.brand_id,
            owner_identity_id: owner.id
          ).order(generation: :desc).first
          invitation = OwnerInvitationRecord.create!(
            brand_id: proposal.brand_id,
            owner_identity_id: owner.id,
            email: owner.email,
            token_digest: Digest::SHA256.hexdigest(token),
            status: "pending",
            invited_by_type: "brand_owner",
            invited_by_id: proposal.proposed_by_id,
            membership_proposal_id: proposal.id,
            expires_at: now + (72 * 60 * 60)
          )
          BrandOwnerMembershipRecord.create!(
            brand_id: proposal.brand_id,
            owner_identity_id: owner.id,
            owner_invitation_id: invitation.id,
            status: "invited",
            generation: predecessor ? predecessor.generation + 1 : 1,
            predecessor_membership_id: predecessor&.id,
            governance_policy_version: proposal.policy_version,
            transition_actor_type: "brand_owner",
            transition_actor_id: proposal.proposed_by_id
          )
          Snapshot::Transition.new(
            delivery_token: token,
            invitation: invitation_snapshot(invitation)
          )
        end

        def end_membership(proposal, now:)
          target = BrandOwnerMembershipRecord.lock.find(proposal.target_membership_id)
          departing = proposal.action == "depart"
          target.update!(
            status: departing ? "departed" : "revoked",
            ended_at: now,
            end_reason: departing ?
              "Voluntary Owner departure after cooling-off period" :
              "Qualified-majority governance removal",
            transition_actor_type: "brand_owner",
            transition_actor_id: proposal.proposed_by_id
          )
          revoke_owner_access(
            target.owner_identity,
            reason: departing ? "owner_membership_departed" : "owner_membership_revoked",
            now:
          )
        end

        def revoke_owner_access(owner, reason:, now:)
          owner.update!(security_version: owner.security_version + 1)
          OwnerAuthenticationSessionRecord.where(
            owner_identity_id: owner.id,
            revoked_at: nil
          ).update_all(
            revoked_at: now,
            revocation_reason: reason,
            updated_at: now
          )
        end

        def empty_transition
          Snapshot::Transition.new(delivery_token: nil, invitation: nil)
        end

        def proposal_snapshot(record)
          Snapshot::Proposal.new(
            id: record.id,
            brand_id: record.brand_id,
            governance_policy_id: record.governance_policy_id,
            policy_version: record.policy_version,
            target_owner_identity_id: record.target_owner_identity_id,
            target_membership_id: record.target_membership_id,
            action: record.action,
            status: record.status,
            eligible_membership_ids: record.eligible_membership_ids.dup.freeze,
            approval_threshold: record.approval_threshold,
            decision_rule: record.decision_rule,
            root_countersign_required: record.root_countersign_required,
            proposed_by_type: record.proposed_by_type,
            proposed_by_id: record.proposed_by_id,
            reason: record.reason,
            correlation_id: record.correlation_id,
            notice_ends_at: record.notice_ends_at,
            execution_due_at: record.execution_due_at,
            review_expires_at: record.review_expires_at,
            expires_at: record.expires_at,
            resolved_at: record.resolved_at,
            executed_at: record.executed_at,
            notification_ids: record.notification_ids.dup.freeze,
            revalidation_result: record.revalidation_result.to_h.freeze
          )
        end


        def policy_snapshot(record)
          Snapshot::Policy.new(
            id: record.id,
            version: record.version,
            status: record.status,
            addition_rule: record.addition_rule,
            removal_rule: record.removal_rule,
            root_countersign_removal: record.root_countersign_removal,
            protect_final_active_owner: record.protect_final_active_owner,
            rules: record.rules.to_h.freeze,
            effective_from: record.effective_from
          )
        end

        def decision_snapshot(record)
          Snapshot::Decision.new(
            decider_type: record.decider_type,
            decider_id: record.decider_id,
            decider_membership_id: record.decider_membership_id,
            decision: record.decision,
            reason: record.reason,
            authentication_session_id: record.authentication_session_id,
            assurance_level: record.assurance_level,
            decided_at: record.decided_at
          )
        end

        def membership_snapshot(record)
          Snapshot::Membership.new(
            id: record.id,
            brand_id: record.brand_id,
            owner_identity_id: record.owner_identity_id,
            status: record.status,
            suspension_proposal_id: record.suspension_proposal_id
          )
        end

        def owner_snapshot(record)
          Snapshot::Owner.new(id: record.id, email: record.email, status: record.status)
        end

        def invitation_snapshot(record)
          Snapshot::Invitation.new(
            id: record.id,
            brand_id: record.brand_id,
            owner_identity_id: record.owner_identity_id,
            email: record.email,
            status: record.status,
            expires_at: record.expires_at,
            created_at: record.created_at
          )
        end
      end
    end
  end
end
