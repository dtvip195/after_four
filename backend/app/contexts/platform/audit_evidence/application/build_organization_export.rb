require "digest"

module Platform
  module AuditEvidence
    module Application
      class BuildOrganizationExport
        include AccessGuard

        MAXIMUM_EVENTS = BoundedEventRange::MAXIMUM_EVENTS

        def initialize(reader:, serializer: CanonicalEventSerializer.new, bounded_range: nil)
          @bounded_range = bounded_range || BoundedEventRange.new(reader: reader)
          @serializer = serializer
        end

        def call(authorization:, from_recorded_at:, through_recorded_at:, maximum_events: MAXIMUM_EVENTS)
          authorization = require_access!(authorization, :export)
          events = bounded_range.call(
            organization_reference: authorization.organization_reference,
            from_recorded_at: from_recorded_at,
            through_recorded_at: through_recorded_at,
            maximum_events: maximum_events
          )

          jsonl = events.map { |event| serializer.call(event) }.join("\n")
          jsonl = "#{jsonl}\n" unless jsonl.empty?
          Contracts::ExportPackage.new(
            organization_reference: authorization.organization_reference,
            from_recorded_at: from_recorded_at,
            through_recorded_at: through_recorded_at,
            event_count: events.length,
            sha256: Digest::SHA256.hexdigest(jsonl),
            jsonl: jsonl.freeze
          ).freeze
        end

        private

        attr_reader :bounded_range, :serializer
      end
    end
  end
end
