module Platform
  module AuditEvidence
    module Application
      module Contracts
        EventPage = Data.define(:events, :next_cursor) do
          def initialize(events:, next_cursor:)
            unless events.is_a?(Array) && events.all? { |event| event.is_a?(OrganizationEvent) }
              raise ArgumentError, "events must contain OrganizationEvent values"
            end
            unless next_cursor.nil? || next_cursor.is_a?(EventCursor)
              raise ArgumentError, "next_cursor must be an EventCursor"
            end

            super(events: events.freeze, next_cursor: next_cursor)
            freeze
          end
        end
      end
    end
  end
end
