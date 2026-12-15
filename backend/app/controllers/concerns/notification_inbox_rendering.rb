module NotificationInboxRendering
  extend ActiveSupport::Concern

  private

  def render_notification_inbox(recipient_kind:, recipient_reference:)
    page_request = Platform::Pagination::Application::PageRequest.new(
      page: params.fetch(:page, Platform::Pagination::Application::PageRequest::DEFAULT_PAGE),
      per_page: params.fetch(:per_page, Platform::Pagination::Application::PageRequest::DEFAULT_PER_PAGE)
    )
    page = PlatformNotificationsComposition.inbox.call(
      recipient_kind:,
      recipient_reference:,
      page_request:
    )
    render_api_success(
      data: { notifications: page.notifications, unread_count: page.unread_count },
      meta: {
        page: page.page,
        per_page: page.per_page,
        total_count: page.total_count,
        total_pages: page.total_pages
      }
    )
  rescue Platform::Notifications::Application::Errors::InvalidInput
    render_api_error(code: "invalid_pagination", message: "Thông tin phân trang thông báo không hợp lệ.",
      status: :unprocessable_content)
  rescue Platform::Notifications::Application::Errors::DeliveryUnavailable
    render_notification_unavailable
  end

  def render_notification_read(recipient_kind:, recipient_reference:)
    notification = PlatformNotificationsComposition.reader.call(
      notification_id: params[:id],
      recipient_kind:,
      recipient_reference:
    )
    render_api_success(data: { notification: })
  rescue Platform::Notifications::Application::Errors::NotFound
    render_api_error(code: "not_found", message: "Không tìm thấy thông báo.", status: :not_found)
  rescue Platform::Notifications::Application::Errors::DeliveryUnavailable
    render_notification_unavailable
  end

  def render_all_notifications_read(recipient_kind:, recipient_reference:)
    count = PlatformNotificationsComposition.reader.call_all(
      recipient_kind:,
      recipient_reference:
    )
    render_api_success(data: { marked_read: count })
  rescue Platform::Notifications::Application::Errors::DeliveryUnavailable
    render_notification_unavailable
  end

  def render_notification_unavailable
    render_api_error(
      code: "notification_store_unavailable",
      message: "Thông báo tạm thời không khả dụng. Vui lòng thử lại sau.",
      status: :service_unavailable,
      retryable: true
    )
  end
end
