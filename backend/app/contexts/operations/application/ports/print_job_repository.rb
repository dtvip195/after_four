module Operations
  module Application
    module Ports
      module PrintJobRepository
        Snapshot = Data.define(
          :id, :organization_id, :branch_id, :original_print_job_id, :source_kind,
          :source_id, :source_number, :intended_destination, :document_snapshot,
          :document_fingerprint, :reprint_reason, :status, :requested_by_actor_id,
          :requested_at, :submitted_at, :completed_at, :version, :latest_reason
        )
        Event = Data.define(:job_id, :event_type, :actor_id, :idempotency_key, :reason)

        class NotFound < StandardError; end
        class DuplicateRequest < StandardError; end
        class Stale < StandardError
          attr_reader :current_version

          def initialize(current_version)
            @current_version = current_version
            super("Print Job version is stale")
          end
        end

        def list(**) = raise NotImplementedError
        def find(**) = raise NotImplementedError
        def find_event(**) = raise NotImplementedError
        def create(**) = raise NotImplementedError
        def transition(**) = raise NotImplementedError
      end
    end
  end
end
