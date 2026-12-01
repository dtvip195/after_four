require "json"
require "time"

module Platform
  module AuditEvidence
    module Application
      class CanonicalEventSerializer
        def call(event)
          raise ArgumentError, "event must be an OrganizationEvent" unless event.is_a?(Contracts::OrganizationEvent)

          JSON.generate(
            "event_id" => event.event_id.to_s,
            "organization_id" => event.organization_reference.to_s,
            "registration_id" => event.registration_id.to_s,
            "producer_key" => event.producer_key,
            "event_type" => event.event_type,
            "event_version" => event.event_version,
            "occurred_at" => event.occurred_at.iso8601(6),
            "recorded_at" => event.recorded_at.iso8601(6),
            "actor_user_id" => event.actor_user_id.to_s,
            "actor_session_id" => event.actor_session_id&.to_s,
            "correlation_id" => event.correlation_id&.to_s,
            "causation_id" => event.causation_id&.to_s,
            "target_type" => event.target_type,
            "target_id" => event.target_id&.to_s,
            "outcome" => event.outcome,
            "stable_attempt_key" => event.stable_attempt_key,
            "metadata" => event.metadata.sort.to_h
          )
        end
      end
    end
  end
end
