module Platform
  module Administration
    module Infrastructure
      module Persistence
        class ActiveRecordAuditTrail
          include Application::Ports::AuditTrail

          def recent(limit:)
            EventRecord.order(occurred_at: :desc).limit(limit).map { |record| snapshot(record) }
          end

          def list(action: nil, actor_type: nil, outcome: nil, limit: 100)
            scope = EventRecord.order(occurred_at: :desc, id: :desc)
            scope = scope.where(action:) if action
            scope = scope.where(actor_type:) if actor_type
            scope = scope.where(outcome:) if outcome
            scope.limit(limit).map { |record| snapshot(record) }
          end

          def actions(actions:, limit: 1_000)
            EventRecord.where(action: actions).order(:recorded_at, :id).limit(limit)
              .map { |record| snapshot(record) }
          end

          def append(attributes:)
            snapshot(EventRecord.create!(attributes))
          end

          private

          def snapshot(record)
            Application::Contracts::AuditEvent.new(
              id: record.id,
              actor_type: record.actor_type,
              actor_id: record.actor_id,
              session_id: record.session_id,
              action: record.action,
              target_type: record.target_type,
              target_id: record.target_id,
              outcome: record.outcome,
              correlation_id: record.correlation_id,
              policy_version: record.policy_version,
              metadata: record.metadata.to_h.freeze,
              occurred_at: record.occurred_at,
              recorded_at: record.recorded_at
            )
          end
        end
      end
    end
  end
end
