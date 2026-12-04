module Preparation
  module Infrastructure
    module Adapters
      class ActiveRecordDispatchOutboxConsumer
        include Application::Ports::DispatchOutboxConsumer

        class EventNotLocked < StandardError; end

        def initialize(record_class: OutboxEvent)
          @record_class = record_class
          @locked_records = {}
        end

        def find(outbox_event_id:)
          event_from(record_class.find(outbox_event_id.to_s))
        end

        def lock(outbox_event_id:)
          record = record_class.lock.find(outbox_event_id.to_s)
          locked_records[record.id.to_s] = record
          event_from(record)
        end

        def acknowledge(event:, now:)
          record = locked_records.fetch(event.id.to_s) do
            raise EventNotLocked, "Outbox event must be locked before acknowledgement"
          end
          record.update!(status: "published", published_at: now, updated_at: now)
        end

        private

        attr_reader :record_class, :locked_records

        def event_from(record)
          Application::Ports::DispatchOutboxConsumer::Event.new(
            id: record.id.to_s,
            event_type: record.event_type,
            aggregate_type: record.aggregate_type,
            aggregate_id: record.aggregate_id.to_s,
            payload: immutable_json(record.payload),
            status: record.status,
            occurred_at: record.occurred_at
          ).freeze
        end

        def immutable_json(value)
          case value
          when Hash
            value.each_with_object({}) do |(key, item), copy|
              copy[key.to_s.freeze] = immutable_json(item)
            end.freeze
          when Array
            value.map { |item| immutable_json(item) }.freeze
          when String
            value.dup.freeze
          when Integer, Float, TrueClass, FalseClass, NilClass
            value
          else
            raise ArgumentError, "Outbox payload contains unsupported evidence"
          end
        end
      end
    end
  end
end
