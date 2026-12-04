module CatalogAdministrationAuthorization
  extend ActiveSupport::Concern

  included do
    attr_reader :current_catalog_identity_authorization
  end

  private

  def authorize_catalog_administration!(operation:)
    capability = CatalogAdministrationAuthorizationAdapter.capability_for(operation)
    authorization_request = Identity::Application::Contracts::OrganizationAuthorizationRequest.new(
      context: current_authorization_context,
      capability:,
      correlation_reference: Identity::Application::Contracts::SafeFailureReference.new(
        catalog_correlation_reference
      )
    )
    result = IdentityComposition.organization_authorization_use_case.call(
      context: current_authorization_context,
      request: authorization_request
    )
    if result.allowed?
      @current_catalog_identity_authorization = result.authorization
      return true
    end

    if result.dependency_unavailable?
      render_api_error(
        code: "service_unavailable",
        message: "Dịch vụ tạm thời chưa sẵn sàng.",
        status: :service_unavailable,
        retryable: true
      )
    else
      render_api_error(
        code: "forbidden",
        message: "Bạn không có quyền thực hiện thao tác này.",
        status: :forbidden
      )
    end
    false
  rescue Identity::Application::Errors::UnexpectedFailure, KeyError, ArgumentError
    render_api_error(
      code: "internal_error",
      message: "Đã xảy ra lỗi hệ thống.",
      status: :internal_server_error
    )
    false
  end

  def catalog_correlation_reference
    candidate = request.request_id.to_s.downcase
    return candidate if Identity::Application::Contracts::SafeFailureReference.valid_value?(candidate)

    SecureRandom.uuid
  end
end
