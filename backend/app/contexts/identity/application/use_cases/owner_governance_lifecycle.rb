require "securerandom"
require "time"

module Identity
  module Application
    module UseCases
      class OwnerGovernanceLifecycle
        Policy = Domain::Policies::EqualOwnerGovernancePolicy
        ACTIVE_STATUSES = %w[pending awaiting_root scheduled under_review].freeze

        Result = Data.define(:proposal, :delivery_token, :event)

        class ReconciliationFailure < StandardError
          attr_reader :failures

          def initialize(failures)
            @failures = failures.freeze
            super("Owner governance reconciliation failed for #{failures.length} proposal(s)")
          end
        end

        def initialize(repository:, brand_directory:, audit_log:, notifications:,
          policy: Policy.new, clock: -> { Time.now.utc })
          @repository = repository
          @brand_directory = brand_directory
          @audit_log = audit_log
          @notifications = notifications
          @policy = policy
          @clock = clock
        end

        def resolve!(proposal_reference, now: clock.call)
          proposal_id = proposal_reference.respond_to?(:id) ? proposal_reference.id : proposal_reference
          repository.transaction do
            proposal = repository.proposal(id: proposal_id, lock: true)
            raise KeyError, "Owner governance proposal not found" unless proposal

            resolve_locked!(proposal, now:)
          end
        end

        def reconcile_due!(now: clock.call, limit: 200)
          ids = repository.due_proposal_ids(now:, statuses: ACTIVE_STATUSES, limit:)
          failures = ids.filter_map do |id|
            resolve!(id, now:)
            nil
          rescue StandardError => error
            [ id, error ].freeze
          end
          raise ReconciliationFailure, failures if failures.any?

          ids.length
        end

        private

        attr_reader :repository, :brand_directory, :audit_log, :notifications, :policy, :clock

        def resolve_locked!(proposal, now:)
          return empty_result(proposal) unless ACTIVE_STATUSES.include?(proposal.status)

          if proposal.status == "under_review" && review_lapsed?(proposal, now:)
            return lapse_emergency_review!(proposal, now:)
          end
          return expire!(proposal, now:) if proposal.expires_at <= now

          resolution = policy.decision(
            policy_version: proposal.policy_version,
            action: proposal.action,
            eligible_membership_ids: proposal.eligible_membership_ids,
            approving_membership_ids: repository.owner_decisions(
              proposal_id: proposal.id,
              decision: "approve"
            ),
            rejecting_membership_ids: repository.owner_decisions(
              proposal_id: proposal.id,
              decision: "reject"
            ),
            root_decision: repository.root_decision(proposal_id: proposal.id),
            root_required: proposal.root_countersign_required,
            approval_threshold: proposal.approval_threshold
          )

          case resolution
          when :rejected
            if proposal.status == "under_review"
              reject_emergency_review!(proposal, now:)
            else
              terminate!(proposal, status: "rejected", now:,
                result: "threshold_unreachable_or_root_rejected")
            end
          when :awaiting_root
            proposal = repository.update_proposal(
              id: proposal.id,
              attributes: { status: "awaiting_root" }
            ) if proposal.status == "pending"
            empty_result(proposal)
          when :emergency_containment
            contain_emergency!(proposal, now:)
          when :approved
            approve!(proposal, now:)
          else
            empty_result(proposal)
          end
        end

        def approve!(proposal, now:)
          if proposal.action == "emergency_suspend"
            if proposal.status == "under_review"
              failure = execution_revalidation_failure(proposal, emergency_review: true)
              return supersede_emergency_review!(proposal, now:, failure:) if failure

              return ratify_emergency!(proposal, now:)
            end

            failure = execution_revalidation_failure(proposal)
            return supersede!(proposal, now:, failure:) if failure

            transition = repository.execute_transition(proposal:, now:)
            proposal = repository.update_proposal(
              id: proposal.id,
              attributes: {
                status: terminal_success_status(proposal),
                resolved_at: now,
                executed_at: now,
                revalidation_result: revalidation_evidence("passed", now:)
              }
            )
            return emit_resolution!(
              proposal,
              now:,
              transition:,
              outcome: "approved",
              title: "Emergency Owner suspension ratified",
              body: "The emergency suspension received its required Owner majority and Root security countersign."
            )
          end

          if proposal.policy_version == Policy::VERSION &&
              proposal.notice_ends_at && proposal.notice_ends_at > now
            proposal = repository.update_proposal(
              id: proposal.id,
              attributes: { status: "scheduled", execution_due_at: proposal.notice_ends_at }
            )
            return emit_resolution!(
              proposal,
              now:,
              outcome: "requested",
              title: "Owner governance threshold reached",
              body: "The required decisions are recorded. The membership change remains in its mandatory notice period."
            )
          end

          failure = execution_revalidation_failure(proposal)
          return supersede!(proposal, now:, failure:) if failure

          transition = repository.execute_transition(proposal:, now:)
          proposal = repository.update_proposal(
            id: proposal.id,
            attributes: {
              status: terminal_success_status(proposal),
              resolved_at: now,
              executed_at: now,
              revalidation_result: revalidation_evidence("passed", now:)
            }
          )
          emit_resolution!(
            proposal,
            now:,
            transition:,
            outcome: "approved",
            title: "Owner governance action executed",
            body: "The approved #{proposal.action.tr('_', ' ')} action passed execution revalidation and was applied."
          )
        end

        def contain_emergency!(proposal, now:)
          return empty_result(proposal) if proposal.status == "under_review"

          failure = execution_revalidation_failure(proposal)
          return supersede!(proposal, now:, failure:) if failure

          repository.execute_transition(proposal:, now:)
          review_expires_at = [ now + (72 * 60 * 60), proposal.expires_at ].min
          proposal = repository.update_proposal(
            id: proposal.id,
            attributes: {
              status: "under_review",
              executed_at: now,
              review_expires_at:,
              revalidation_result: revalidation_evidence("emergency_containment_passed", now:)
            }
          )
          emit_resolution!(
            proposal,
            now:,
            outcome: "approved",
            title: "Emergency Owner suspension in effect",
            body: "Root countersigned temporary containment. The non-target Owner majority must ratify it by #{review_expires_at.utc.iso8601} or the membership restores automatically."
          )
        end

        def ratify_emergency!(proposal, now:)
          proposal = repository.update_proposal(
            id: proposal.id,
            attributes: {
              status: "executed",
              resolved_at: now,
              revalidation_result: revalidation_evidence("emergency_review_ratified", now:)
            }
          )
          emit_resolution!(
            proposal,
            now:,
            outcome: "approved",
            title: "Emergency Owner suspension ratified",
            body: "The required non-target Owner majority ratified the emergency suspension before its review deadline."
          )
        end

        def lapse_emergency_review!(proposal, now:)
          restored = repository.restore_emergency_membership(proposal:, now:)
          result = restored ?
            "emergency_review_lapsed_auto_restored" :
            "emergency_review_lapsed_target_changed"
          proposal = repository.update_proposal(
            id: proposal.id,
            attributes: {
              status: "expired",
              resolved_at: now,
              revalidation_result: revalidation_evidence(result, now:)
            }
          )
          emit_resolution!(
            proposal,
            now:,
            outcome: "failed",
            title: "Emergency Owner suspension review expired",
            body: restored ?
              "The review deadline passed without the required majority. The Owner membership was restored automatically; prior sessions remain revoked." :
              "The review deadline passed after another terminal membership transition had already taken effect."
          )
        end

        def reject_emergency_review!(proposal, now:)
          restored = repository.restore_emergency_membership(proposal:, now:)
          result = restored ?
            "emergency_review_rejected_auto_restored" :
            "emergency_review_rejected_target_changed"
          proposal = repository.update_proposal(
            id: proposal.id,
            attributes: {
              status: "rejected",
              resolved_at: now,
              revalidation_result: revalidation_evidence(result, now:)
            }
          )
          emit_resolution!(
            proposal,
            now:,
            outcome: "denied",
            title: "Emergency Owner suspension rejected",
            body: restored ?
              "The required Owner majority became unreachable. The membership was restored; prior sessions remain revoked." :
              "The required Owner majority became unreachable after another membership transition had already taken effect."
          )
        end

        def supersede_emergency_review!(proposal, now:, failure:)
          restored = repository.restore_emergency_membership(proposal:, now:)
          suffix = restored ? "auto_restored" : "target_changed"
          supersede!(proposal, now:, failure: "#{failure}_#{suffix}")
        end

        def expire!(proposal, now:)
          terminate!(proposal, status: "expired", now:, result: "proposal_expired")
        end

        def supersede!(proposal, now:, failure:)
          terminate!(proposal, status: "superseded", now:, result: failure)
        end

        def terminate!(proposal, status:, now:, result:)
          proposal = repository.update_proposal(
            id: proposal.id,
            attributes: {
              status:,
              resolved_at: now,
              revalidation_result: revalidation_evidence(result, now:)
            }
          )
          emit_resolution!(
            proposal,
            now:,
            outcome: status == "rejected" ? "denied" : "failed",
            title: "Owner governance proposal #{status.tr('_', ' ')}",
            body: "The proposal reached the terminal #{status.tr('_', ' ')} state without applying a membership change."
          )
        end

        def execution_revalidation_failure(proposal, emergency_review: false)
          policy_snapshot = repository.policy(id: proposal.governance_policy_id)
          return "policy_snapshot_missing" unless policy_snapshot
          return "policy_version_mismatch" unless policy_snapshot.version == proposal.policy_version
          unless [ Policy::LEGACY_VERSION, Policy::VERSION ].include?(proposal.policy_version)
            return "unsupported_policy_version"
          end

          brand = brand_directory.find_brand(id: proposal.brand_id, lock: true)
          return "brand_missing" unless brand

          eligible = repository.memberships(ids: proposal.eligible_membership_ids, lock: true)
          eligible_by_id = eligible.each_with_object({}) do |membership, index|
            index[membership.id.to_s] = membership
          end
          proposal.eligible_membership_ids.each do |membership_id|
            evidence = eligible_by_id[membership_id.to_s]
            unless evidence && evidence.brand_id == proposal.brand_id && evidence.status == "active"
              return "eligible_membership_changed"
            end
          end
          eligible_owner_ids = eligible.map(&:owner_identity_id)
          eligible_owners = repository.owners(ids: eligible_owner_ids, lock: true)
          return "eligible_owner_identity_changed" unless eligible_owners.length == eligible_owner_ids.uniq.length
          return "eligible_owner_identity_changed" unless eligible_owners.all? { |owner| owner.status == "active" }

          return add_revalidation_failure(proposal) if proposal.action == "add"

          target = repository.membership(
            id: proposal.target_membership_id,
            brand_id: proposal.brand_id,
            lock: true
          )
          return "target_membership_missing" unless target
          return "target_membership_changed" unless target.owner_identity_id == proposal.target_owner_identity_id

          target_owner = repository.owner(id: proposal.target_owner_identity_id, lock: true)
          return "target_owner_identity_missing" unless target_owner
          if proposal.action == "restore" && target_owner.status != "active"
            return "target_owner_identity_changed"
          end

          expected_statuses = case proposal.action
          when "emergency_suspend" then emergency_review ? %w[suspended] : %w[active]
          when "restore" then %w[suspended]
          when "remove" then %w[active suspended]
          else %w[active]
          end
          return "target_membership_changed" unless expected_statuses.include?(target.status)
          if emergency_review && target.suspension_proposal_id != proposal.id
            return "target_suspension_proposal_changed"
          end

          if %w[depart suspend emergency_suspend remove].include?(proposal.action) &&
              target.status == "active" && repository.active_membership_count(
                brand_id: proposal.brand_id
              ) <= 1
            return "final_active_owner_protected"
          end
          nil
        rescue KeyError
          "brand_missing"
        end

        def add_revalidation_failure(proposal)
          owner = repository.owner(id: proposal.target_owner_identity_id, lock: true)
          return "target_owner_unavailable" unless owner && %w[invited active].include?(owner.status)
          if repository.membership_exists?(
            brand_id: proposal.brand_id,
            owner_identity_id: proposal.target_owner_identity_id,
            statuses: %w[invited active suspended]
          )
            return "target_membership_already_exists"
          end

          nil
        end

        def emit_resolution!(proposal, now:, outcome:, title:, body:, transition: nil)
          event = audit_log.append!(
            actor_type: "system",
            actor_id: nil,
            session_id: nil,
            action: "owner.governance.#{proposal.status}",
            target_type: "owner_membership_proposal",
            target_id: proposal.id,
            outcome:,
            correlation_id: proposal.correlation_id,
            policy_version: proposal.policy_version,
            metadata: {
              brand_id: proposal.brand_id,
              action: proposal.action,
              approval_threshold: proposal.approval_threshold,
              revalidation_result: proposal.revalidation_result
            },
            occurred_at: now,
            recorded_at: now
          )
          notification_ids = notifications.publish_resolution(
            proposal:,
            event:,
            participants: repository.participants(proposal:),
            invitation: transition&.invitation,
            token: transition&.delivery_token,
            title:,
            body:
          )
          proposal = repository.append_notification_ids(
            proposal_id: proposal.id,
            notification_ids:
          )
          Result.new(
            proposal:,
            delivery_token: transition&.delivery_token,
            event:
          )
        end

        def empty_result(proposal)
          Result.new(proposal:, delivery_token: nil, event: nil)
        end

        def review_lapsed?(proposal, now:)
          (proposal.review_expires_at && proposal.review_expires_at <= now) ||
            proposal.expires_at <= now
        end

        def terminal_success_status(proposal)
          proposal.policy_version == Policy::LEGACY_VERSION ? "approved" : "executed"
        end

        def revalidation_evidence(result, now:)
          { "result" => result, "checked_at" => now.utc.iso8601(6) }.freeze
        end
      end
    end
  end
end
