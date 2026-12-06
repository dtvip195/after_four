module Platform
  module Notifications
    module Application
      module Contracts
        PublishedNotification = Data.define(:notification_id, :delivery_id, :created)
      end
    end
  end
end
