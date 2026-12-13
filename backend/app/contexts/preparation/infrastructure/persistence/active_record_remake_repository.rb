module Preparation
  module Infrastructure
    module Persistence
      class ActiveRecordRemakeRepository
        include Application::Ports::RemakeRepository

        def initialize(audit_log:)
          @audit_log = audit_log
        end

        def list(case_id:, authorization:)
          RemakeRecord.where(
            order_cancellation_case_id: case_id,
            organization_id: authorization.organization_id,
            branch_id: authorization.branch_id
          ).order(:requested_at, :id).map { |record| snapshot(record) }
        end

        def request(case_id:, order_id:, item_id:, reason:, idempotency_key:, authorization:, now:)
          transaction do
            existing = RemakeRecord.find_by(
              branch_id: authorization.branch_id, request_idempotency_key: idempotency_key
            )
            return replay_request!(
              existing, case_id:, order_id:, item_id:, reason:, authorization:
            ) if existing
            item = PreparationItemRecord.lock.find_by!(
              id: item_id, order_id: order_id, status: %w[in_progress completed]
            )
            record = RemakeRecord.create!(
              id: SecureRandom.uuid,
              organization_id: authorization.organization_id,
              branch_id: authorization.branch_id,
              order_id: order_id,
              order_cancellation_case_id: case_id,
              original_preparation_item_id: item.id,
              status: "requested",
              reason: reason,
              requested_by_actor_id: authorization.actor_id,
              request_idempotency_key: idempotency_key,
              requested_at: now,
              created_at: now,
              updated_at: now
            )
            audit!(record, authorization, "requested", idempotency_key, now)
            snapshot(record)
          end
        rescue ActiveRecord::RecordNotFound
          raise Domain::Errors::RuleViolation.new("remake_not_allowed", "Remake requires started Preparation")
        rescue ActiveRecord::RecordNotUnique
          existing = RemakeRecord.find_by!(
            branch_id: authorization.branch_id, request_idempotency_key: idempotency_key
          )
          replay_request!(existing, case_id:, order_id:, item_id:, reason:, authorization:)
        end

        def approve(remake_id:, case_id:, idempotency_key:, authorization:, now:)
          transition(remake_id:, case_id:, authorization:, idempotency_key:, now:, from: "requested", to: "approved") do |record|
            record.approved_by_actor_id = authorization.actor_id
            record.approval_idempotency_key = idempotency_key
            record.approved_at = now
          end
        end

        def queue(remake_id:, case_id:, idempotency_key:, authorization:, now:)
          transition(remake_id:, case_id:, authorization:, idempotency_key:, now:, from: "approved", to: "queued") do |record|
            record.queued_by_actor_id = authorization.actor_id
            record.queue_idempotency_key = idempotency_key
            record.queued_at = now
          end
        end

        def complete(remake_id:, case_id:, idempotency_key:, authorization:, now:)
          transition(remake_id:, case_id:, authorization:, idempotency_key:, now:, from: "queued", to: "completed") do |record|
            record.completed_by_actor_id = authorization.actor_id
            record.completion_idempotency_key = idempotency_key
            record.completed_at = now
          end
        end

        private

        attr_reader :audit_log

        def transition(remake_id:, case_id:, authorization:, idempotency_key:, now:, from:, to:)
          transaction do
            record = RemakeRecord.lock.find_by!(
              id: remake_id,
              order_cancellation_case_id: case_id,
              organization_id: authorization.organization_id,
              branch_id: authorization.branch_id
            )
            replay_key = if to == "approved"
              record.approval_idempotency_key
            elsif to == "completed"
              record.completion_idempotency_key
            else
              record.queue_idempotency_key
            end
            if record.status == to && replay_key == idempotency_key
              return snapshot(record) if transition_actor_id(record, to) == authorization.actor_id.to_s

              raise Domain::Errors::RuleViolation.new(
                "idempotency_conflict", "Remake key was used by another actor"
              )
            end
            unless record.status == from
              raise Domain::Errors::RuleViolation.new("remake_transition_not_allowed", "Remake transition is not allowed")
            end
            yield(record)
            record.status = to
            record.updated_at = now
            record.save!
            audit!(record, authorization, to, idempotency_key, now)
            snapshot(record)
          end
        rescue ActiveRecord::RecordNotFound
          raise Domain::Errors::RuleViolation.new("resource_not_found", "Remake was not found")
        end

        def transaction(&)
          ActiveRecord::Base.transaction(isolation: :serializable, &)
        rescue ActiveRecord::SerializationFailure, ActiveRecord::Deadlocked
          raise Domain::Errors::RuleViolation.new("concurrent_modification", "Remake changed concurrently")
        end

        def replay_request!(record, case_id:, order_id:, item_id:, reason:, authorization:)
          unless record.organization_id.to_s == authorization.organization_id.to_s &&
              record.order_cancellation_case_id.to_s == case_id.to_s &&
              record.order_id.to_s == order_id.to_s &&
              record.original_preparation_item_id.to_s == item_id.to_s &&
              record.reason == reason &&
              record.requested_by_actor_id.to_s == authorization.actor_id.to_s
            raise Domain::Errors::RuleViolation.new(
              "idempotency_conflict", "Remake key was used with different input"
            )
          end
          snapshot(record)
        end

        def transition_actor_id(record, status)
          actor_id = case status
          when "approved" then record.approved_by_actor_id
          when "queued" then record.queued_by_actor_id
          when "completed" then record.completed_by_actor_id
          end
          actor_id.to_s
        end

        def audit!(record, authorization, operation, idempotency_key, now)
          audit_log.remake_transition(
            branch_id: record.branch_id,
            actor_id: authorization.actor_id,
            remake_id: record.id,
            order_id: record.order_id,
            case_id: record.order_cancellation_case_id,
            operation: operation,
            command_key: idempotency_key,
            now: now
          )
        end

        def snapshot(record)
          {
            id: record.id.to_s,
            order_id: record.order_id.to_s,
            case_id: record.order_cancellation_case_id.to_s,
            original_item_id: record.original_preparation_item_id.to_s,
            status: record.status,
            reason: record.reason,
            requested_by_actor_id: record.requested_by_actor_id.to_s,
            approved_by_actor_id: record.approved_by_actor_id&.to_s,
            queued_by_actor_id: record.queued_by_actor_id&.to_s,
            completed_by_actor_id: record.completed_by_actor_id&.to_s,
            requested_at: record.requested_at,
            approved_at: record.approved_at,
            queued_at: record.queued_at,
            completed_at: record.completed_at
          }.freeze
        end
      end
    end
  end
end
