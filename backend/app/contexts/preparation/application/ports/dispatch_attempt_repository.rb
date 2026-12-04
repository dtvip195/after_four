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
          :failure_reference
        )

        class IntegrityFailure < StandardError; end

        def start(dispatch_id:, outbox_event_id:, attempt_key:, system_invocation_id:, now:)
          raise NotImplementedError
        end

        def succeed(attempt_id:, now:)
          raise NotImplementedError
        end

        def fail(attempt_id:, classification:, error_code:, failure_reference:, now:)
          raise NotImplementedError
        end
      end
    end
  end
end
