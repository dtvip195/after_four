module Platform
  module Notifications
    module Application
      class InspectDeliveryHealth
        def initialize(store:, clock: -> { Time.now.utc })
          @store = store
          @clock = clock
        end

        def call
          store.operational_snapshot(now: clock.call.utc)
        end

        private

        attr_reader :store, :clock
      end
    end
  end
end
