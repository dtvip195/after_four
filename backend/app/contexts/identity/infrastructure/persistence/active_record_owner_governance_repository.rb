require "digest"
require "securerandom"

module Identity
  module Infrastructure
    module Persistence
      class ActiveRecordOwnerGovernanceRepository
        include Application::Ports::OwnerGovernanceRepository

        Snapshot = Application::Contracts::OwnerGovernanceSnapshot

        def initialize(brand_directory:)
          @brand_directory = brand_directory
        end

        def transaction(&block)
          OwnerAssignmentProposalRecord.transaction(&block)
        end

        def due_proposal_ids(now:, statuses:, limit:)
          OwnerAssignmentProposalRecord.where(status: statuses)
            .where(
              "expires_at <= :now OR execution_due_at <= :now OR review_expires_at <= :now",
              now:
            ).order(:expires_at, :id).limit(limit).pluck(:id)
        end

        def proposal(id:, lock: false)
          scope = lock ? OwnerAssignmentProposalRecord.lock : OwnerAssignmentProposalRecord
          record = scope.find_by(id:)
          record && proposal_snapshot(record)
        end

        def list_proposals(brand_id: nil, limit: 200)
          scope = OwnerAssignmentProposalRecord.order(created_at: :desc)
          scope = scope.where(brand_id:) if brand_id
          scope.limit(limit).map { |record| proposal_snapshot(record) }
        end

        def update_proposal(id:, attributes:)
          record = OwnerAssignmentProposalRecord.find(id)
          requested_time = attributes[:updated_at] || Time.current
          monotonic_time = [ requested_time, record.updated_at + Rational(1, 1_000_000) ].max
          record.update!(attributes.merge(updated_at: monotonic_time))
          proposal_snapshot(record)
        end

        def create_proposal(attributes:)
          proposal_snapshot(OwnerAssignmentProposalRecord.create!(attributes))
        end

        def owner_decisions(proposal_id:, decision:)
          OwnerAssignmentDecisionRecord.where(
            proposal_id:,
            decider_type: "brand_owner",
            decision:
          ).pluck(:decider_assignment_id)
        end

        def root_decision(proposal_id:)
          OwnerAssignmentDecisionRecord.where(
            proposal_id:,
            decider_type: "platform_root"
          ).pick(:decision)
        end

        def decisions(proposal_id:)
          OwnerAssignmentDecisionRecord.where(proposal_id:).order(:decided_at).map do |record|
            decision_snapshot(record)
          end
        end

        def create_decision(attributes:)
          decision_snapshot(OwnerAssignmentDecisionRecord.create!(attributes))
        end

        def policy(id:)
          record = OwnerGovernancePolicyRecord.find_by(id:)
          record && policy_snapshot(record)
        end

        def current_policy(version:, status:)
          record = OwnerGovernancePolicyRecord.find_by(version:, status:)
          record && policy_snapshot(record)
        end

        def assignments(ids:, lock: false)
          scope = OwnerBrandAssignmentRecord.where(id: ids).order(:id)
          scope = scope.lock if lock
          scope.map { |record| assignment_snapshot(record) }
        end

        def assignment(id:, brand_id: nil, statuses: nil, suspension_proposal_id: nil, lock: false)
          scope = lock ? OwnerBrandAssignmentRecord.lock : OwnerBrandAssignmentRecord
          scope = scope.where(id:)
          scope = scope.where(brand_id:) if brand_id
          scope = scope.where(status: statuses) if statuses
          scope = scope.where(suspension_proposal_id:) if suspension_proposal_id
          record = scope.first
          record && assignment_snapshot(record)
        end

        def active_assignment_count(brand_id:)
          OwnerBrandAssignmentRecord.where(brand_id:, status: "active").count
        end

        def active_assignments(brand_id:, lock: false)
          scope = OwnerBrandAssignmentRecord.where(brand_id:, status: "active").order(:id)
          scope = scope.lock if lock
          scope.map { |record| assignment_snapshot(record) }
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

        def assignment_exists?(brand_id:, owner_identity_id:, statuses:)
          OwnerBrandAssignmentRecord.where(
            brand_id:,
            owner_identity_id:,
            status: statuses
          ).exists?
        end

        def issue_owner_admission_invitation(brand_id:, owner_identity_id:, root_identity_id:,
          policy_version:, now:)
          token = SecureRandom.urlsafe_base64(32)
          transition = nil
          transaction do
            brand = brand_directory.resolve_active(identifier: brand_id, lock: true)
            owner = OwnerIdentityRecord.lock.find_by(id: owner_identity_id, status: "active")
            return nil unless brand && owner&.email.present?
            return :owner_already_assigned if OwnerBrandAssignmentRecord.where(
              owner_identity_id:, status: %w[active suspended]
            ).exists?
            return :invitation_pending if OwnerInvitationRecord.where(
              brand_id:, owner_identity_id:, status: "pending"
            ).exists?

            invitation = OwnerInvitationRecord.create!(
              brand_id:,
              owner_identity_id:,
              email: owner.email,
              token_digest: Digest::SHA256.hexdigest(token),
              status: "pending",
              invited_by_type: "platform_root",
              invited_by_id: root_identity_id,
              owner_assignment_proposal_id: nil,
              expires_at: now + (72 * 60 * 60)
            )
            transition = Snapshot::Transition.new(
              delivery_token: token,
              invitation: invitation_snapshot(invitation)
            )
          end
          transition
        end

        def revoke_root_invitation(id:, root_identity_id:, now:)
          invitation = OwnerInvitationRecord.lock.find_by(
            id:,
            invited_by_type: "platform_root",
            invited_by_id: root_identity_id,
            status: "pending"
          )
          return unless invitation

          invitation.update!(status: "revoked", revoked_at: now)
          invitation_snapshot(invitation)
        end

        def accept_invitation(token:, owner_identifier:, password:, now:)
          assignment = nil
          transaction do
            invitation = OwnerInvitationRecord.lock.find_by(
              token_digest: Digest::SHA256.hexdigest(token.to_s),
              status: "pending"
            )
            return nil unless invitation
            if invitation.expires_at <= now
              invitation.update!(status: "expired", revoked_at: now)
              return nil
            end

            owner = OwnerIdentityRecord.lock.find(invitation.owner_identity_id)
            identifier = owner_identifier.to_s.strip.downcase
            valid_identifier = [ owner.id.to_s.downcase, owner.owner_code.to_s.downcase ]
              .include?(identifier)
            valid_password = password.to_s.length.between?(12, 128) && owner.authenticate(password.to_s)
            return nil unless valid_identifier && valid_password && owner.status == "active"
            return nil if OwnerBrandAssignmentRecord.where(owner_identity_id: owner.id)
              .where.not(status: "ended").exists?

            assigned_by_type = invitation.invited_by_type == "platform_root" ?
              "platform_root" : "owner_governance"
            assigned_by_id = invitation.owner_assignment_proposal_id || invitation.invited_by_id
            invitation.update!(status: "accepted", accepted_at: now)
            record = OwnerBrandAssignmentRecord.create!(
              owner_identity_id: owner.id,
              brand_id: invitation.brand_id,
              status: "active",
              assigned_at: now,
              assigned_by_type:,
              assigned_by_id:
            )
            assignment = assignment_snapshot(record)
          end
          assignment
        rescue ActiveRecord::RecordNotUnique, ActiveRecord::InvalidForeignKey
          raise Application::Errors::OwnerInvitationConflict
        end

        def execute_transition(proposal:, now:)
          case proposal.action
          when "add"
            issue_owner_invitation(proposal, now:)
          when "suspend", "emergency_suspend"
            target = OwnerBrandAssignmentRecord.lock.find(proposal.target_assignment_id)
            target.update!(
              status: "suspended",
              suspended_at: now,
              suspension_proposal_id: proposal.id
            )
            revoke_owner_access(target.owner_identity, reason: "owner_assignment_suspended", now:)
            empty_transition
          when "restore"
            OwnerBrandAssignmentRecord.lock.find(proposal.target_assignment_id).update!(
              status: "active",
              suspended_at: nil,
              suspension_proposal_id: nil
            )
            empty_transition
          when "remove", "depart"
            end_assignment(proposal, now:)
            empty_transition
          else
            raise ArgumentError, "unsupported Owner governance action"
          end
        end

        def restore_emergency_assignment(proposal:, now:)
          target = OwnerBrandAssignmentRecord.lock.find_by(
            id: proposal.target_assignment_id,
            status: "suspended",
            suspension_proposal_id: proposal.id
          )
          return false unless target

          target.update!(
            status: "active",
            suspended_at: nil,
            suspension_proposal_id: nil,
            updated_at: now
          )
          true
        end

        def participants(proposal:)
          assignment_ids = proposal.eligible_assignment_ids.dup
          assignment_ids << proposal.target_assignment_id if proposal.target_assignment_id
          owner_ids = OwnerBrandAssignmentRecord.where(id: assignment_ids.compact.uniq)
            .pluck(:owner_identity_id)
          owner_ids << proposal.target_owner_identity_id
          owners(ids: owner_ids.compact.uniq)
        end

        def append_notification_ids(proposal_id:, notification_ids:)
          record = OwnerAssignmentProposalRecord.lock.find(proposal_id)
          combined = (record.notification_ids + Array(notification_ids).compact.map(&:to_s)).uniq
          unless combined == record.notification_ids
            monotonic_time = [ Time.current, record.updated_at + Rational(1, 1_000_000) ].max
            record.update!(notification_ids: combined, updated_at: monotonic_time)
          end
          proposal_snapshot(record)
        end

        private

        attr_reader :brand_directory

        def issue_owner_invitation(proposal, now:)
          token = SecureRandom.urlsafe_base64(32)
          owner = OwnerIdentityRecord.find(proposal.target_owner_identity_id)
          invitation = OwnerInvitationRecord.create!(
            brand_id: proposal.brand_id,
            owner_identity_id: owner.id,
            email: owner.email,
            token_digest: Digest::SHA256.hexdigest(token),
            status: "pending",
            invited_by_type: "brand_owner",
            invited_by_id: proposal.proposed_by_id,
            owner_assignment_proposal_id: proposal.id,
            expires_at: now + (72 * 60 * 60)
          )
          Snapshot::Transition.new(
            delivery_token: token,
            invitation: invitation_snapshot(invitation)
          )
        end

        def end_assignment(proposal, now:)
          target = OwnerBrandAssignmentRecord.lock.find(proposal.target_assignment_id)
          departing = proposal.action == "depart"
          target.update!(
            status: "ended",
            ended_at: now,
            end_reason: departing ?
              "Voluntary Owner departure after cooling-off period" :
              "Qualified-majority governance removal",
            suspension_proposal_id: nil
          )
          revoke_owner_access(
            target.owner_identity,
            reason: departing ? "owner_assignment_departed" : "owner_assignment_removed",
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
            target_assignment_id: record.target_assignment_id,
            action: record.action,
            status: record.status,
            eligible_assignment_ids: record.eligible_assignment_ids.dup.freeze,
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
            decider_assignment_id: record.decider_assignment_id,
            decision: record.decision,
            reason: record.reason,
            authentication_session_id: record.authentication_session_id,
            assurance_level: record.assurance_level,
            decided_at: record.decided_at
          )
        end

        def assignment_snapshot(record)
          Snapshot::Assignment.new(
            id: record.id,
            brand_id: record.brand_id,
            owner_identity_id: record.owner_identity_id,
            status: record.status,
            suspension_proposal_id: record.suspension_proposal_id,
            assigned_by_type: record.assigned_by_type,
            assigned_by_id: record.assigned_by_id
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
