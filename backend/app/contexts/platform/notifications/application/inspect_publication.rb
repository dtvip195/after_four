module Platform
  module Notifications
    module Application
      class InspectPublication
        def initialize(store:)
          @store = store
        end

        def published?(source_event_key:, recipient_kind: nil, recipient_reference: nil)
          store.published?(
            source_event_key:,
            recipient_kind:,
            recipient_reference:
          )
        end

        private

        attr_reader :store
      end
    end
  end
end
