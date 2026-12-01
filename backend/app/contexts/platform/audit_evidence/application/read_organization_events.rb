module Platform
  module AuditEvidence
    module Application
      class ReadOrganizationEvents
        include AccessGuard

        MAXIMUM_PAGE_SIZE = 200

        def initialize(reader:)
          @reader = reader
        end

        def call(authorization:, cursor: nil, limit: 100)
          authorization = require_access!(authorization, :read)
          unless limit.is_a?(Integer) && limit.positive? && limit <= MAXIMUM_PAGE_SIZE
            raise ArgumentError, "limit must be between 1 and #{MAXIMUM_PAGE_SIZE}"
          end
          unless cursor.nil? || cursor.is_a?(Contracts::EventCursor)
            raise ArgumentError, "cursor must be an EventCursor"
          end

          events = reader.read_page(
            organization_reference: authorization.organization_reference,
            cursor: cursor,
            limit: limit + 1
          )
          raise Errors::StorageUnavailable unless valid_events?(
            events,
            authorization.organization_reference
          )

          more = events.length > limit
          selected = events.first(limit)
          next_cursor = if more
            last = selected.last
            Contracts::EventCursor.new(recorded_at: last.recorded_at, event_id: last.event_id.to_s)
          end
          Contracts::EventPage.new(events: selected, next_cursor: next_cursor)
        rescue Ports::EventReader::Unavailable
          raise Errors::StorageUnavailable
        end

        private

        attr_reader :reader

        def valid_events?(events, organization_reference)
          events.is_a?(Array) && events.all? do |event|
            event.is_a?(Contracts::OrganizationEvent) &&
              event.organization_reference == organization_reference
          end
        end
      end
    end
  end
end
