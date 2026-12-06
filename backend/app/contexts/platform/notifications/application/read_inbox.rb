module Platform
  module Notifications
    module Application
      class ReadInbox
        INBOX_KINDS = %w[platform_root owner workforce].freeze

        def initialize(store:)
          @store = store
        end

        def call(recipient_kind:, recipient_reference:, page_request:)
          validate_recipient!(recipient_kind, recipient_reference)
          unless page_request.is_a?(Platform::Pagination::Application::PageRequest)
            raise Errors::InvalidInput
          end

          store.inbox(recipient_kind:, recipient_reference:, page_request:)
        rescue Platform::Pagination::Application::PageRequest::InvalidPage,
          Platform::Pagination::Application::PageRequest::InvalidPerPage, ArgumentError, TypeError
          raise Errors::InvalidInput
        end

        private

        attr_reader :store

        def validate_recipient!(kind, reference)
          raise Errors::AccessDenied unless INBOX_KINDS.include?(kind.to_s)
          if kind.to_s == "platform_root"
            raise Errors::AccessDenied unless reference.to_s == "platform-root"
          elsif !reference.to_s.match?(Domain::Recipient::UUID)
            raise Errors::AccessDenied
          end
        end
      end
    end
  end
end
