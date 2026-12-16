require "securerandom"

module Identity
  module Application
    module UseCases
      class OwnerGovernanceAdministration
        ACTIVE_PROPOSAL_STATUSES = %w[pending awaiting_root scheduled under_review].freeze
        OWNER_DECISION_STATUSES = %w[pending awaiting_root under_review].freeze
        ACTIONS = %w[add depart suspend emergency_suspend remove restore].freeze
        POLICY_VERSION = Domain::Policies::EqualOwnerGovernancePolicy::VERSION

        def initialize(repository:, lifecycle:, audit_log:,
          policy: Domain::Policies::EqualOwnerGovernancePolicy.new,
          clock: -> { Time.now.utc }, correlation_id: -> { SecureRandom.uuid })
          @repository = repository
          @lifecycle = lifecycle
          @audit_log = audit_log
          @policy = policy
          @clock = clock
          @correlation_id = correlation_id
        end

        def list(context:)
          assignment = actor_assignment!(context)
          lifecycle.reconcile_due!
          {
            proposals: repository.list_proposals(brand_id: assignment.brand_id, limit: 200)
              .map { |proposal| serialize_proposal(proposal) }
          }
        end

        def create_proposal(context:, action:, reason:, target_owner_identity_id: nil,
          target_assignment_id: nil)
          action = action.to_s
          raise ArgumentError, "unsupported Owner governance action" unless ACTIONS.include?(action)

          result = nil
          repository.transaction do
            now = clock.call
            actor = actor_assignment!(context, lock: true)
            current_policy = repository.current_policy(version: POLICY_VERSION, status: "approved")
            raise OwnerAdministrationErrors::Conflict unless current_policy

            active_assignments = repository.active_assignments(brand_id: actor.brand_id, lock: true)
            target_owner, target_assignment = governance_target!(
              action:,
              context:,
              actor:,
              target_owner_identity_id:,
              target_assignment_id:
            )
            protect_final_owner!(action:, target_assignment:, active_assignments:)

            plan = policy.plan(
              action:,
              active_assignment_ids: active_assignments.map(&:id),
              target_assignment_id: target_assignment&.id,
              suspension_root_countersigned: suspension_root_countersigned?(target_assignment)
            )
            proposal = repository.create_proposal(attributes: {
              brand_id: actor.brand_id,
              target_owner_identity_id: target_owner.id,
              target_assignment_id: target_assignment&.id,
              action:,
              status: "pending",
              governance_policy_id: current_policy.id,
              policy_version: current_policy.version,
              eligible_assignment_ids: plan.eligible_assignment_ids,
              approval_threshold: plan.approval_threshold,
              decision_rule: plan.decision_rule,
              proposed_by_type: "brand_owner",
              proposed_by_id: context.owner_identity_id,
              reason: required_reason(reason),
              root_countersign_required: plan.root_countersign_required,
              notice_ends_at: plan.notice_period.positive? ? now + plan.notice_period : nil,
              correlation_id: correlation_id.call,
              expires_at: now + plan.proposal_lifetime
            })
            record_proposer_approval!(proposal:, actor:, context:, now:) if
              plan.eligible_assignment_ids.include?(actor.id)
            append_audit!(
              context:,
              actor_assignment_id: actor.id,
              action: "owner.governance.proposal_created",
              proposal:,
              outcome: "requested",
              now:
            )
            result = lifecycle.resolve!(proposal, now:)
          end

          payload = { proposal: serialize_proposal(result.proposal) }
          payload[:delivery_token] = result.delivery_token if result.delivery_token
          payload
        end

        def decide(context:, proposal_id:, decision:, reason:)
          result = nil
          repository.transaction do
            now = clock.call
            actor = actor_assignment!(context, lock: true)
            proposal = repository.proposal(id: proposal_id, lock: true)
            unless proposal&.brand_id == actor.brand_id &&
                OWNER_DECISION_STATUSES.include?(proposal.status)
              raise KeyError, "Owner governance proposal not found"
            end
            raise OwnerAdministrationErrors::Conflict if proposal.expires_at <= now
            raise ArgumentError, "ineligible Owner governance voter" unless
              proposal.eligible_assignment_ids.include?(actor.id)
            raise ArgumentError, "invalid Owner governance decision" unless
              %w[approve reject].include?(decision.to_s)

            repository.create_decision(attributes: {
              proposal_id: proposal.id,
              decider_type: "brand_owner",
              decider_id: context.owner_identity_id,
              decider_assignment_id: actor.id,
              decision: decision.to_s,
              reason: required_reason(reason),
              authentication_session_id: context.session_id,
              assurance_level: "owner_session",
              decided_at: now
            })
            append_audit!(
              context:,
              actor_assignment_id: actor.id,
              action: "owner.governance.decision_recorded",
              proposal:,
              outcome: decision.to_s == "approve" ? "approved" : "denied",
              now:,
              metadata: { decision: decision.to_s }
            )
            result = lifecycle.resolve!(proposal, now:)
          end

          payload = { proposal: serialize_proposal(result.proposal) }
          payload[:delivery_token] = result.delivery_token if result.delivery_token
          payload
        end

        def cancel_departure(context:, proposal_id:, reason:)
          proposal = nil
          repository.transaction do
            now = clock.call
            actor = actor_assignment!(context, lock: true)
            proposal = repository.proposal(id: proposal_id, lock: true)
            unless proposal&.brand_id == actor.brand_id && proposal.action == "depart" &&
                %w[pending scheduled].include?(proposal.status) &&
                proposal.proposed_by_type == "brand_owner" &&
                proposal.proposed_by_id == context.owner_identity_id
              raise KeyError, "Owner departure proposal not found"
            end
            raise OwnerAdministrationErrors::Conflict if proposal.expires_at <= now
            if repository.decisions(proposal_id: proposal.id).any? do |record|
              record.decider_type == "platform_root"
            end
              raise OwnerAdministrationErrors::Conflict
            end

            proposal = repository.update_proposal(
              id: proposal.id,
              attributes: {
                status: "cancelled",
                resolved_at: now,
                cancellation_reason: required_reason(reason),
                revalidation_result: {
                  "result" => "cancelled_by_departing_owner",
                  "checked_at" => now.utc.iso8601(6)
                }
              }
            )
            append_audit!(
              context:,
              actor_assignment_id: actor.id,
              action: "owner.governance.departure_cancelled",
              proposal:,
              outcome: "revoked",
              now:
            )
          end
          { proposal: serialize_proposal(proposal) }
        end

        private

        attr_reader :repository, :lifecycle, :audit_log, :policy, :clock, :correlation_id

        def actor_assignment!(context, lock: false)
          assignment = repository.assignment(
            id: context.owner_brand_assignment_id,
            brand_id: context.brand_id,
            statuses: %w[active],
            lock:
          )
          unless assignment&.owner_identity_id == context.owner_identity_id
            raise KeyError, "active Owner Brand assignment not found"
          end

          assignment
        end

        def governance_target!(action:, context:, actor:, target_owner_identity_id:,
          target_assignment_id:)
          if action == "add"
            owner = repository.owner(id: target_owner_identity_id, lock: true)
            raise KeyError, "target Owner not found" unless owner&.status == "active"
            if owner.id == context.owner_identity_id || repository.assignment_exists?(
              brand_id: actor.brand_id,
              owner_identity_id: owner.id,
              statuses: %w[active suspended]
            )
              raise OwnerAdministrationErrors::Conflict
            end
            return [ owner, nil ]
          end

          target = repository.assignment(
            id: target_assignment_id,
            brand_id: actor.brand_id,
            statuses: action == "restore" ? %w[suspended] : %w[active suspended],
            lock: true
          )
          raise KeyError, "target Owner assignment not found" unless target
          if action == "depart"
            unless target.id == actor.id && target.owner_identity_id == context.owner_identity_id
              raise ArgumentError, "an Owner may depart only their own assignment"
            end
          elsif target.owner_identity_id == context.owner_identity_id
            raise ArgumentError, "an Owner cannot govern their own assignment"
          end
          owner = repository.owner(id: target.owner_identity_id, lock: true)
          raise KeyError, "target Owner not found" unless owner

          [ owner, target ]
        end

        def protect_final_owner!(action:, target_assignment:, active_assignments:)
          return unless %w[depart suspend emergency_suspend remove].include?(action)
          return unless target_assignment&.status == "active"
          return if active_assignments.length > 1

          raise OwnerAdministrationErrors::Conflict,
            "a Brand must retain at least one active Owner"
        end

        def suspension_root_countersigned?(target_assignment)
          proposal_id = target_assignment&.suspension_proposal_id
          proposal_id && repository.root_decision(proposal_id:) == "approve"
        end

        def record_proposer_approval!(proposal:, actor:, context:, now:)
          repository.create_decision(attributes: {
            proposal_id: proposal.id,
            decider_type: "brand_owner",
            decider_id: context.owner_identity_id,
            decider_assignment_id: actor.id,
            decision: "approve",
            reason: "Proposal submitted and approved by proposer",
            authentication_session_id: context.session_id,
            assurance_level: "owner_session",
            decided_at: now
          })
        end

        def append_audit!(context:, actor_assignment_id:, action:, proposal:, outcome:, now:,
          metadata: {})
          audit_log.append!(
            actor_type: "brand_owner",
            actor_id: context.owner_identity_id,
            session_id: context.session_id,
            action:,
            target_type: "owner_assignment_proposal",
            target_id: proposal.id,
            outcome:,
            correlation_id: proposal.correlation_id,
            policy_version: proposal.policy_version,
            metadata: {
              brand_id: proposal.brand_id,
              target_owner_identity_id: proposal.target_owner_identity_id,
              target_assignment_id: proposal.target_assignment_id,
              governance_action: proposal.action,
              approval_threshold: proposal.approval_threshold,
              eligible_assignment_ids: proposal.eligible_assignment_ids,
              actor_owner_brand_assignment_id: actor_assignment_id
            }.merge(metadata),
            occurred_at: now,
            recorded_at: now
          )
        end

        def required_reason(value)
          text = value.to_s.strip
          raise ArgumentError, "Owner governance reason is required" if text.empty? || text.length > 2_000

          text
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
