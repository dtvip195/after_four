module Preparation
  module Application
    module Ports
      module DispatchOutboxConsumer
        Event = Data.define(
          :id, :event_type, :aggregate_type, :aggregate_id, :payload, :status, :occurred_at
        )

        def find(outbox_event_id:)
          raise NotImplementedError
        end

        def lock(outbox_event_id:)
          raise NotImplementedError
        end

        def acknowledge(event:, now:)
          raise NotImplementedError
        end
      end
    end
  end
end
