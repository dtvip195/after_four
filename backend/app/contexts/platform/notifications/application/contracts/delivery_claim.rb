module Platform
  module Notifications
    module Application
      module Contracts
        DeliveryClaim = Data.define(
          :delivery_id,
          :lease_token,
          :attempt_number,
          :idempotency_key,
          :recipient_email,
          :from_email,
          :subject,
          :html,
          :text,
          :tags
        )
      end
    end
  end
end
