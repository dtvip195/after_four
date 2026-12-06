module Platform
  module Notifications
    module Application
      module Contracts
        InboxPage = Data.define(:notifications, :page, :per_page, :total_count, :total_pages, :unread_count) do
          def initialize(notifications:, page:, per_page:, total_count:, total_pages:, unread_count:)
            super(
              notifications: notifications.map { |item| item.dup.freeze }.freeze,
              page:, per_page:, total_count:, total_pages:, unread_count:
            )
          end
        end
      end
    end
  end
end
