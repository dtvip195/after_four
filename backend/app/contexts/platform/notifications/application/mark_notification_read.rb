module Platform
  module Notifications
    module Application
      class MarkNotificationRead
        def initialize(store:, clock: -> { Time.now.utc })
          @store = store
          @clock = clock
        end

        def call(notification_id:, recipient_kind:, recipient_reference:)
          updated = store.mark_read(
            notification_id:,
            recipient_kind:,
            recipient_reference:,
            now: clock.call.utc
          )
          raise Errors::NotFound unless updated

          updated
        end

        def call_all(recipient_kind:, recipient_reference:)
          store.mark_all_read(
            recipient_kind:,
            recipient_reference:,
            now: clock.call.utc
          )
        end

        private

        attr_reader :store, :clock
      end
    end
  end
end
