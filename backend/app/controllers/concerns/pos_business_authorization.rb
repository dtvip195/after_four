module PosBusinessAuthorization
  extend ActiveSupport::Concern

  HIDDEN_DENIAL_REASONS = %i[
    brand_scope_denied
    authority_absent
    workforce_ineligible
  ].freeze

  included do
    attr_reader :current_business_authorization, :current_order_read_scope
    self.owner_brand_operational_session_enabled = true
  end

  private

  def authorize_pos_business!(capability:, branch_reference:, resource_branch_reference:,
    action_intent: nil, require_order_read_scope: false, order_reference: nil,
    capability_discriminator: nil)
    @api_authorization_capability_discriminator = capability_discriminator
    result = if owner_pos_context?
      unless current_authorization_context.selected_branch_id == branch_reference.value
        deny_current_api_request!
        render_resource_not_found
        return false
      end

      authorization_request = Identity::Application::Contracts::OwnerBusinessAuthorizationRequest.new(
        context: current_authorization_context,
        capability: capability,
        branch_id: branch_reference,
        resource_branch_id: resource_branch_reference,
        correlation_reference: Identity::Application::Contracts::SafeFailureReference.new(
          pos_correlation_reference
        )
      )
      AccessControlComposition.owner_business_authorization.call(
        context: current_authorization_context,
        request: authorization_request
      )
    else
      authorization_request = Identity::Application::Contracts::BusinessAuthorizationRequest.new(
        context: current_authorization_context,
        capability: capability,
        branch_id: branch_reference,
        resource_branch_id: resource_branch_reference,
        correlation_reference: Identity::Application::Contracts::SafeFailureReference.new(
          pos_correlation_reference
        )
      )
      IdentityComposition.business_authorization_use_case.call(
        context: current_authorization_context,
        request: authorization_request
      )
    end

    if result.allowed?
      @current_business_authorization = result.authorization
      routed_order_reference = order_reference
      if routed_order_reference.nil? && params.key?(:order_id)
        routed_order_reference = params[:order_id]
      end
      if require_order_read_scope || routed_order_reference
        unless establish_order_read_scope!(routed_order_reference)
          deny_current_api_request!
          return false
        end
      end
      @current_api_authorization_scope = authorize_current_api_request!(
        authorization: current_business_authorization,
        order_read_scope: current_order_read_scope,
        capability_discriminator:
      )
      @current_business_authorization = current_api_authorization_scope.authorization
      @current_order_read_scope = current_api_authorization_scope.order_read_scope
      return true
    end

    deny_current_api_request!
    render_pos_authorization_failure(result)
    false
  rescue Identity::Application::Errors::UnexpectedFailure
    render_internal_error
    false
  end

  def owner_pos_context?
    Identity::Application::Contracts::TrustedOwnerContext.trusted?(
      current_authorization_context
    )
  end

  def establish_order_read_scope!(order_reference = nil)
    @current_order_read_scope = OrderingOrderReadScopeAdapter.new.call(
      identity_authorization: current_business_authorization
    )
    return true unless order_reference

    typed_order_reference = if order_reference.instance_of?(Orders::Application::Contracts::OrderReference)
      order_reference
    else
      Orders::Application::Contracts::OrderReference.new(order_reference)
    end
    result = OrderingComposition.order_read_query.call(
      branch_reference: Orders::Application::Contracts::BranchReference.new(
        current_business_authorization.branch_id
      ),
      order_reference: typed_order_reference,
      read_scope: current_order_read_scope
    )
    return true if result.found?
    return render_order_visibility_unavailable if result.unavailable?
    if result.inconsistent?
      render_internal_error
      return false
    end

    render_resource_not_found
    false
  rescue ArgumentError
    render_resource_not_found
    false
  rescue Orders::Domain::Errors::RuleViolation => error
    return render_order_visibility_unavailable if error.code == "branch_context_unavailable"

    render_resource_not_found
    false
  rescue Orders::Application::Errors::UnexpectedFailure
    render_internal_error
    false
  end

  def render_order_visibility_unavailable
    render_api_error(
      code: "service_unavailable",
      message: "Dịch vụ tạm thời chưa sẵn sàng.",
      status: :service_unavailable,
      retryable: true
    )
    false
  end

  def render_pos_authorization_failure(result)
    if result.dependency_unavailable?
      render_api_error(
        code: "service_unavailable",
        message: "Dịch vụ tạm thời chưa sẵn sàng.",
        status: :service_unavailable,
        retryable: true
      )
    elsif result.denied? && HIDDEN_DENIAL_REASONS.include?(result.reason)
      render_resource_not_found
    else
      render_api_error(
        code: "forbidden",
        message: "Bạn không có quyền thực hiện thao tác này.",
        status: :forbidden
      )
    end
  end

  def render_resource_not_found
    deny_current_api_request! unless pundit_policy_authorized?
    render_api_error(
      code: "resource_not_found",
      message: "Không tìm thấy dữ liệu yêu cầu.",
      status: :not_found
    )
  end

  def render_internal_error
    render_api_error(
      code: "internal_error",
      message: "Đã xảy ra lỗi hệ thống.",
      status: :internal_server_error
    )
  end

  def pos_correlation_reference
    candidate = request.request_id.to_s.downcase
    return candidate if Identity::Application::Contracts::SafeFailureReference.valid_value?(candidate)

    SecureRandom.uuid
  end
end
