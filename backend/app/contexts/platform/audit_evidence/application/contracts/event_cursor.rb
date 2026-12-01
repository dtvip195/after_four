module Platform
  module AuditEvidence
    module Application
      module Contracts
        class EventCursor
          attr_reader :recorded_at, :event_id

          def initialize(recorded_at:, event_id:)
            unless recorded_at.instance_of?(Time) && recorded_at.utc?
              raise ArgumentError, "recorded_at must be a UTC Time"
            end

            @recorded_at = recorded_at.dup.freeze
            @event_id = Domain::UuidReference.new(event_id)
            freeze
          end
        end
      end
    end
  end
end
