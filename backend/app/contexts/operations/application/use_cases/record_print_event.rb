module Operations
  module Application
    module UseCases
      class RecordPrintEvent
        Result = Data.define(:snapshot, :replayed)
        EVENTS = %w[submitted_to_browser operator_confirmed failed unknown fallback_used].freeze

        def initialize(repository:, clock:)
          @repository = repository
          @clock = clock
        end

        def call(
          organization_id:, branch_id:, job_id:, event_type:, actor_id:, reason:,
          expected_version:, idempotency_key:
        )
          raise ArgumentError, "Print event is invalid" unless EVENTS.include?(event_type)
          key = idempotency_key.to_s
          raise ArgumentError, "Idempotency key is invalid" unless key.length.between?(16, 200)
          normalized_reason = normalize_reason(reason)
          if %w[failed unknown fallback_used].include?(event_type) && normalized_reason.nil?
            raise ArgumentError, "Print outcome reason is required"
          end
          existing = repository.find_event(
            branch_id: branch_id, event_type: event_type, idempotency_key: key
          )
          return replay(existing, organization_id, branch_id, job_id, actor_id, normalized_reason) if existing

          snapshot = repository.transition(
            organization_id: organization_id,
            branch_id: branch_id,
            id: job_id,
            event_type: event_type,
            actor_id: actor_id,
            reason: normalized_reason,
            expected_version: Integer(expected_version),
            idempotency_key: key,
            occurred_at: clock.call
          )
          Result.new(snapshot: snapshot, replayed: false)
        rescue Ports::PrintJobRepository::DuplicateRequest
          existing = repository.find_event(
            branch_id: branch_id, event_type: event_type, idempotency_key: key
          )
          replay(existing, organization_id, branch_id, job_id, actor_id, normalized_reason)
        end

        private

        attr_reader :repository, :clock

        def replay(event, organization_id, branch_id, job_id, actor_id, reason)
          snapshot = event && repository.find(
            organization_id: organization_id, branch_id: branch_id, id: event.job_id
          )
          unless snapshot && snapshot.id == job_id && event.actor_id == actor_id && event.reason == reason
            raise ArgumentError, "Print event key has different input"
          end

          Result.new(snapshot: snapshot, replayed: true)
        end

        def normalize_reason(reason)
          return nil if reason.nil? || reason.to_s.strip.empty?

          value = reason.to_s.strip.gsub(/\s+/, " ")
          raise ArgumentError, "Print outcome reason is too long" if value.length > 500

          value
        end
      end
    end
  end
end
