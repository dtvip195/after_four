module CatalogAdministrationAuthorization
  extend ActiveSupport::Concern

  included do
    attr_reader :current_catalog_identity_authorization
    self.owner_brand_operational_session_enabled = true
  end

  private

  def authorize_catalog_administration!(operation:)
    capability = CatalogAdministrationAuthorizationAdapter.capability_for(operation)
    selected_branch = if owner_operational_session?
      current_authorization_context.selected_branch_id
    else
      current_authorization_context.branch_id
    end
    resource_branch = params[:branch_id].presence || selected_branch
    unless selected_branch && resource_branch == selected_branch
      deny_current_api_request!
      render_resource_not_found
      return false
    end
    result = if owner_operational_session?
      authorization_request = Identity::Application::Contracts::OwnerBusinessAuthorizationRequest.new(
        context: current_authorization_context,
        capability:,
        branch_id: Identity::Application::Contracts::IdentityBranchReference.new(selected_branch),
        resource_branch_id: Identity::Application::Contracts::IdentityBranchReference.new(
          resource_branch
        ),
        correlation_reference: Identity::Application::Contracts::SafeFailureReference.new(
          catalog_correlation_reference
        )
      )
      AccessControlComposition.owner_business_authorization.call(
        context: current_authorization_context,
        request: authorization_request
      )
    else
      authorization_request = Identity::Application::Contracts::BrandAuthorizationRequest.new(
        context: current_authorization_context,
        capability:,
        correlation_reference: Identity::Application::Contracts::SafeFailureReference.new(
          catalog_correlation_reference
        )
      )
      IdentityComposition.brand_authorization_use_case.call(
        context: current_authorization_context,
        request: authorization_request
      )
    end
    if result.allowed?
      @current_catalog_identity_authorization = result.authorization
      @current_api_authorization_scope = authorize_current_api_request!(
        authorization: current_catalog_identity_authorization
      )
      @current_catalog_identity_authorization = current_api_authorization_scope.authorization
      return true
    end

    deny_current_api_request!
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
