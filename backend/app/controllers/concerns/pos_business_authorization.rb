module PosBusinessAuthorization
  extend ActiveSupport::Concern

  HIDDEN_DENIAL_REASONS = %i[
    organization_scope_denied
    authority_absent
    workforce_ineligible
  ].freeze

  included do
    attr_reader :current_business_authorization
  end

  private

  def authorize_pos_business!(capability:, branch_reference:, resource_branch_reference:,
    action_intent: nil)
    permission_profile_context =
      current_authorization_context&.brand_id.present? &&
      current_authorization_context&.workforce_branch_membership_id.present?
    action_assurance_reference = permission_profile_context ? nil :
      resolve_action_assurance_reference(action_intent)
    return false if action_intent && !permission_profile_context && action_assurance_reference.nil?

    authorization_request = Identity::Application::Contracts::BusinessAuthorizationRequest.new(
      context: current_authorization_context,
      capability: capability,
      branch_id: branch_reference,
      resource_branch_id: resource_branch_reference,
      correlation_reference: Identity::Application::Contracts::SafeFailureReference.new(
        pos_correlation_reference
      ),
      action_intent: permission_profile_context ? nil : action_intent,
      action_assurance_reference:
    )
    result = IdentityComposition.business_authorization_use_case.call(
      context: current_authorization_context,
      request: authorization_request
    )

    if result.allowed?
      @current_business_authorization = result.authorization
      return true
    end

    render_pos_authorization_failure(result)
    false
  rescue Identity::Application::Errors::UnexpectedFailure
    render_internal_error
    false
  end

  def resolve_action_assurance_reference(action_intent)
    return nil unless action_intent

    value = request.headers["X-Action-Assurance"]
    unless Identity::Application::Contracts::SafeFailureReference.valid_value?(value)
      render_api_error(
        code: "action_step_up_required",
        message: "Xác thực lại thao tác nhạy cảm trước khi tiếp tục.",
        status: :forbidden
      )
      return nil
    end

    Identity::Application::Contracts::SafeFailureReference.new(value)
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
