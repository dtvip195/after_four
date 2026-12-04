module Preparation
  module Application
    module Ports
      module DispatchAttemptRepository
        Attempt = Data.define(
          :id,
          :dispatch_id,
          :outbox_event_id,
          :attempt_number,
          :attempt_key,
          :system_invocation_id,
          :status,
          :started_at,
          :completed_at,
          :failure_classification,
          :error_code,
          :failure_reference,
          :lease_token,
          :lease_owner,
          :lease_expires_at,
          :heartbeat_at
        )

        Candidate = Data.define(
          :outbox_event_id,
          :event_type,
          :aggregate_type,
          :dispatch_id,
          :outbox_status,
          :available_at,
          :attempt_count,
          :latest_attempt,
          :quarantined
        )

        class IntegrityFailure < StandardError; end
        class InvalidCandidate < StandardError
          attr_reader :code

          def initialize(code)
            @code = code
            super(code)
          end
        end

        def list_due(limit:, now:)
          raise NotImplementedError
        end

        def claim(
          outbox_event_id:, system_invocation_id:, lease_token:, lease_owner:,
          lease_expires_at:, maximum_attempts:, now:
        )
          raise NotImplementedError
        end

        def active(attempt_id:, lease_token:, now:)
          raise NotImplementedError
        end

        def heartbeat(attempt_id:, lease_token:, lease_expires_at:, now:)
          raise NotImplementedError
        end

        def succeed(attempt_id:, lease_token:, now:)
          raise NotImplementedError
        end

        def fail(
          attempt_id:, lease_token:, classification:, error_code:, failure_reference:,
          retry_at:, now:
        )
          raise NotImplementedError
        end

        def quarantine(
          outbox_event_id:, reason_code:, failure_reference:, system_invocation_id:, now:
        )
          raise NotImplementedError
        end
      end
    end
  end
end
