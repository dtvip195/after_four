module Platform
  module AuditEvidence
    module Application
      class BoundedEventRange
        MAXIMUM_EVENTS = 1_000

        def initialize(reader:)
          @reader = reader
        end

        def call(organization_reference:, from_recorded_at:, through_recorded_at:, maximum_events:)
          validate!(from_recorded_at, through_recorded_at, maximum_events)
          events = reader.read_bounded_range(
            organization_reference: organization_reference,
            from_recorded_at: from_recorded_at,
            through_recorded_at: through_recorded_at,
            maximum: maximum_events + 1
          )
          raise Errors::StorageUnavailable unless valid_events?(events, organization_reference)
          raise Errors::ExportTooLarge if events.length > maximum_events

          events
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

        def validate!(from_recorded_at, through_recorded_at, maximum_events)
          timestamps = [ from_recorded_at, through_recorded_at ]
          unless timestamps.all? { |value| value.instance_of?(Time) && value.utc? } &&
              from_recorded_at <= through_recorded_at
            raise ArgumentError, "range must contain ordered UTC Times"
          end
          unless maximum_events.is_a?(Integer) && maximum_events.positive? && maximum_events <= MAXIMUM_EVENTS
            raise ArgumentError, "maximum_events is outside the approved bound"
          end
        end
      end
    end
  end
end
