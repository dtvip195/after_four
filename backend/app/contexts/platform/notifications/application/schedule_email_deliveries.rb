module Platform
  module Notifications
    module Application
      class ScheduleEmailDeliveries
        MAXIMUM_BATCH = 100

        def initialize(store:, clock: -> { Time.now.utc })
          @store = store
          @clock = clock
        end

        def call(limit: MAXIMUM_BATCH)
          bounded_limit = Integer(limit)
          raise Errors::InvalidInput unless bounded_limit.between?(1, MAXIMUM_BATCH)

          store.due_delivery_ids(limit: bounded_limit, now: clock.call.utc)
        rescue ArgumentError, TypeError
          raise Errors::InvalidInput
        end

        private

        attr_reader :store, :clock
      end
    end
  end
end
