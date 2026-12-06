module Platform
  module Notifications
    module Application
      class PublishNotification
        def initialize(store:)
          @store = store
        end

        def call(intent:)
          raise Errors::InvalidInput unless intent.is_a?(Domain::NotificationIntent)

          store.publish(intent:)
        rescue ArgumentError, TypeError
          raise Errors::DeliveryUnavailable
        end

        private

        attr_reader :store
      end
    end
  end
end
