module Platform
  module Notifications
    module Application
      module Contracts
        ProviderEvent = Data.define(
          :provider,
          :provider_event_id,
          :provider_message_id,
          :event_type,
          :occurred_at,
          :payload_digest
        )
      end
    end
  end
end
