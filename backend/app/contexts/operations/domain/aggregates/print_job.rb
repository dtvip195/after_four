module Operations
  module Domain
    module Aggregates
      class PrintJob
        STATUSES = %w[requested submitted_to_browser operator_confirmed failed unknown fallback_used].freeze

        attr_reader :id, :branch_id, :source_kind, :source_id, :requested_by_actor_id,
          :requested_at, :status, :lock_version, :submitted_at, :completed_at

        def self.requested(id:, branch_id:, source_kind:, source_id:, requested_by_actor_id:, requested_at:)
          new(
            id:, branch_id:, source_kind:, source_id:, requested_by_actor_id:, requested_at:,
            status: "requested", lock_version: 0, submitted_at: nil, completed_at: nil
          )
        end

        def initialize(**attributes)
          attributes.each { |name, value| instance_variable_set("@#{name}", value) }
          raise ArgumentError, "Print Job status is invalid" unless STATUSES.include?(status)
        end

        def submit_to_browser(actor_id:, expected_version:, now:)
          transition!(from: "requested", to: "submitted_to_browser", expected_version:)
          @submitted_at = now
          self
        end

        def confirm_output(actor_id:, expected_version:, now:)
          transition!(from: "submitted_to_browser", to: "operator_confirmed", expected_version:)
          @completed_at = now
          self
        end

        def fail(actor_id:, expected_version:, now:)
          finish!(to: "failed", expected_version: expected_version, now: now)
        end

        def mark_unknown(actor_id:, expected_version:, now:)
          finish!(to: "unknown", expected_version: expected_version, now: now)
        end

        def use_fallback(actor_id:, expected_version:, now:)
          unless %w[requested submitted_to_browser failed unknown].include?(status)
            raise Errors::RuleViolation.new("invalid_state_transition", "Print fallback state is invalid")
          end
          ensure_version!(expected_version)
          @status = "fallback_used"
          @completed_at = now
          @lock_version += 1
          self
        end

        def printed?
          status == "operator_confirmed"
        end

        private

        def transition!(from:, to:, expected_version:)
          unless status == from
            raise Errors::RuleViolation.new("invalid_state_transition", "Print Job state is invalid")
          end
          ensure_version!(expected_version)
          @status = to
          @lock_version += 1
        end

        def finish!(to:, expected_version:, now:)
          unless status == "submitted_to_browser"
            raise Errors::RuleViolation.new("invalid_state_transition", "Print Job has not been submitted")
          end
          ensure_version!(expected_version)
          @status = to
          @completed_at = now
          @lock_version += 1
          self
        end

        def ensure_version!(expected_version)
          return if expected_version == lock_version

          raise Errors::RuleViolation.new(
            "concurrent_modification",
            "Print Job version is stale",
            details: { current_version: lock_version }
          )
        end
      end
    end
  end
end
