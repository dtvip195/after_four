require "digest"

module Platform
  module AuditEvidence
    module Application
      class BuildIntegrityManifest
        include AccessGuard

        MAXIMUM_EVENTS = BuildOrganizationExport::MAXIMUM_EVENTS

        def initialize(reader:, serializer: CanonicalEventSerializer.new, bounded_range: nil)
          @bounded_range = bounded_range || BoundedEventRange.new(reader: reader)
          @serializer = serializer
        end

        def call(authorization:, from_recorded_at:, through_recorded_at:, maximum_events: MAXIMUM_EVENTS)
          authorization = require_access!(authorization, :integrity_manifest)
          events = bounded_range.call(
            organization_reference: authorization.organization_reference,
            from_recorded_at: from_recorded_at,
            through_recorded_at: through_recorded_at,
            maximum_events: maximum_events
          )

          canonical = events.map { |event| serializer.call(event) }.join("\n")
          canonical = "#{canonical}\n" unless canonical.empty?
          Contracts::IntegrityManifest.new(
            organization_reference: authorization.organization_reference,
            from_recorded_at: from_recorded_at,
            through_recorded_at: through_recorded_at,
            event_count: events.length,
            first_event_id: events.first&.event_id&.to_s,
            last_event_id: events.last&.event_id&.to_s,
            sha256: Digest::SHA256.hexdigest(canonical)
          ).freeze
        end

        private

        attr_reader :bounded_range, :serializer
      end
    end
  end
end
