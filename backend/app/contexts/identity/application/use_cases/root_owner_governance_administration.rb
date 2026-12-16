require "securerandom"

module Identity
  module Application
    module UseCases
      class RootOwnerGovernanceAdministration
        OWNER_ADMISSION_POLICY_VERSION = Domain::Policies::PlatformRootOwnerAdmissionPolicy::VERSION

        def initialize(repository:, lifecycle:, audit_log:, invitation_notifications:,
          policy: Domain::Policies::EqualOwnerGovernancePolicy.new,
          clock: -> { Time.now.utc }, correlation_id: -> { SecureRandom.uuid })
          @repository = repository
          @lifecycle = lifecycle
          @audit_log = audit_log
          @invitation_notifications = invitation_notifications
          @policy = policy
          @clock = clock
          @correlation_id = correlation_id
        end

        def invite_owner(context:, brand_id:, owner_identity_id:)
          transition = event = nil
          repository.transaction do
            now = clock.call
            transition = repository.issue_owner_admission_invitation(
              brand_id:,
              owner_identity_id:,
              root_identity_id: context.root_identity_id,
              policy_version: OWNER_ADMISSION_POLICY_VERSION,
              now:
            )
            raise KeyError, "Brand or Owner not found" unless transition
            if transition.is_a?(Symbol)
              raise Platform::Administration::Application::Errors::Conflict
            end

            event = append_audit!(
              context:,
              action: "platform.owner.assignment_invitation_created",
              target_type: "owner_invitation",
              target_id: transition.invitation.id,
              outcome: "requested",
              policy_version: OWNER_ADMISSION_POLICY_VERSION,
              metadata: {
                brand_id:,
                owner_identity_id:,
                expires_at: transition.invitation.expires_at
              },
              now:
            )
          end
          invitation_notifications.deliver(
            invitation: transition.invitation,
            token: transition.delivery_token,
            event:
          )
          {
            invitation: serialize_invitation(transition.invitation),
            delivery_token: transition.delivery_token
          }
        end

        def revoke_invitation(context:, invitation_id:, reason:)
          invitation = nil
          repository.transaction do
            now = clock.call
            invitation = repository.revoke_root_invitation(
              id: invitation_id,
              root_identity_id: context.root_identity_id,
              now:
            )
            unless invitation
              raise Platform::Administration::Application::Errors::NotFound
            end

            append_audit!(
              context:,
              action: "platform.owner.assignment_invitation_revoked",
              target_type: "owner_invitation",
              target_id: invitation.id,
              outcome: "revoked",
              policy_version: OWNER_ADMISSION_POLICY_VERSION,
              metadata: {
                brand_id: invitation.brand_id,
                owner_identity_id: invitation.owner_identity_id,
                reason: required_reason(reason)
              },
              now:
            )
          end
          { invitation: serialize_invitation(invitation) }
        end

        def emergency_suspend(context:, target_assignment_id:, reason:)
          result = nil
          repository.transaction do
            now = clock.call
            target = repository.assignment(
              id: target_assignment_id,
              statuses: %w[active],
              lock: true
            )
            raise KeyError, "target Owner assignment not found" unless target
            active = repository.active_assignments(brand_id: target.brand_id, lock: true)
            if active.length <= 1
              raise Platform::Administration::Application::Errors::Conflict,
                "a Brand must retain at least one active Owner"
            end
            owner = repository.owner(id: target.owner_identity_id, lock: true)
            raise KeyError, "target Owner not found" unless owner&.status == "active"

            current_policy = current_policy!
            plan = policy.plan(
              action: "emergency_suspend",
              active_assignment_ids: active.map(&:id),
              target_assignment_id: target.id
            )
            proposal = repository.create_proposal(attributes: {
              brand_id: target.brand_id,
              target_owner_identity_id: target.owner_identity_id,
              target_assignment_id: target.id,
              action: "emergency_suspend",
              status: "awaiting_root",
              governance_policy_id: current_policy.id,
              policy_version: current_policy.version,
              eligible_assignment_ids: plan.eligible_assignment_ids,
              approval_threshold: plan.approval_threshold,
              decision_rule: plan.decision_rule,
              proposed_by_type: "platform_root",
              proposed_by_id: context.root_identity_id,
              reason: required_reason(reason),
              root_countersign_required: true,
              notice_ends_at: nil,
              correlation_id: correlation_id.call,
              expires_at: now + plan.proposal_lifetime
            })
            repository.create_decision(attributes: root_decision_attributes(
              proposal:,
              context:,
              decision: "approve",
              reason: "Platform Root emergency containment",
              now:
            ))
            append_audit!(
              context:,
              action: "platform.owner.emergency_containment_requested",
              target_type: "owner_assignment_proposal",
              target_id: proposal.id,
              outcome: "approved",
              policy_version: proposal.policy_version,
              metadata: proposal_metadata(proposal),
              now:
            )
            result = lifecycle.resolve!(proposal, now:)
          end
          { proposal: serialize_proposal(result.proposal) }
        end

        def decide(context:, proposal_id:, decision:, reason:)
          result = nil
          repository.transaction do
            now = clock.call
            proposal = repository.proposal(id: proposal_id, lock: true)
            raise KeyError, "Owner governance proposal not found" unless proposal

            root_veto = proposal.action == "depart" &&
              %w[pending scheduled].include?(proposal.status) && decision.to_s == "reject"
            countersign = proposal.root_countersign_required &&
              proposal.status == "awaiting_root" && %w[approve reject].include?(decision.to_s)
            raise KeyError, "Root decision not admitted for this proposal" unless root_veto || countersign
            raise Platform::Administration::Application::Errors::Conflict if proposal.expires_at <= now

            repository.create_decision(attributes: root_decision_attributes(
              proposal:,
              context:,
              decision: decision.to_s,
              reason:,
              now:
            ))
            append_audit!(
              context:,
              action: root_veto ?
                "platform.owner.departure_vetoed" : "platform.owner.governance_countersigned",
              target_type: "owner_assignment_proposal",
              target_id: proposal.id,
              outcome: decision.to_s == "approve" ? "approved" : "denied",
              policy_version: proposal.policy_version,
              metadata: proposal_metadata(proposal).merge(decision: decision.to_s),
              now:
            )
            result = lifecycle.resolve!(proposal, now:)
          end
          { proposal: serialize_proposal(result.proposal) }
        end

        private

        attr_reader :repository, :lifecycle, :audit_log, :invitation_notifications,
          :policy, :clock, :correlation_id

        def root_decision_attributes(proposal:, context:, decision:, reason:, now:)
          {
            proposal_id: proposal.id,
            decider_type: "platform_root",
            decider_id: context.root_identity_id,
            decider_assignment_id: nil,
            decision:,
            reason: required_reason(reason),
            authentication_session_id: context.session_id,
            assurance_level: "root_step_up",
            decided_at: now
          }
        end

        def append_audit!(context:, action:, target_type:, target_id:, outcome:,
          policy_version:, metadata:, now:)
          audit_log.append!(
            actor_type: "platform_root",
            actor_id: context.root_identity_id,
            session_id: context.session_id,
            action:,
            target_type:,
            target_id:,
            outcome:,
            correlation_id: correlation_id.call,
            policy_version:,
            metadata:,
            occurred_at: now,
            recorded_at: now
          )
        end

        def proposal_metadata(proposal)
          {
            brand_id: proposal.brand_id,
            target_owner_identity_id: proposal.target_owner_identity_id,
            target_assignment_id: proposal.target_assignment_id,
            governance_action: proposal.action,
            approval_threshold: proposal.approval_threshold,
            eligible_assignment_ids: proposal.eligible_assignment_ids
          }
        end

        def required_reason(value)
          text = value.to_s.strip
          raise ArgumentError if text.empty? || text.length > 2_000

          text
        end

        def serialize_invitation(invitation)
          {
            id: invitation.id,
            brand_id: invitation.brand_id,
            owner_identity_id: invitation.owner_identity_id,
            email: invitation.email,
            status: invitation.status,
            expires_at: invitation.expires_at,
            created_at: invitation.created_at
          }
        end

        def serialize_proposal(proposal)
          {
            id: proposal.id,
            brand_id: proposal.brand_id,
            target_owner_identity_id: proposal.target_owner_identity_id,
            target_assignment_id: proposal.target_assignment_id,
            action: proposal.action,
            status: proposal.status,
            policy_version: proposal.policy_version,
            eligible_assignment_ids: proposal.eligible_assignment_ids,
            approval_threshold: proposal.approval_threshold,
            decision_rule: proposal.decision_rule,
            root_countersign_required: proposal.root_countersign_required,
            notice_ends_at: proposal.notice_ends_at,
            review_expires_at: proposal.review_expires_at,
            expires_at: proposal.expires_at,
            resolved_at: proposal.resolved_at,
            executed_at: proposal.executed_at,
            revalidation_result: proposal.revalidation_result
          }
        end
      end
    end
  end
end
