module ApiAuthorizationEnforcement
  extend ActiveSupport::Concern

  included do
    before_action :prepare_api_authorization!
    after_action :verify_api_authorization!
    rescue_from Pundit::NotAuthorizedError, with: :render_pundit_denial
  end

  private

  def prepare_api_authorization!
    @api_authorization_entry = Api::V1::ApiAuthorizationRegistry.fetch(
      controller_path,
      action_name
    )
    return if api_authorization_entry.protected?

    skip_authorization
    skip_policy_scope
  end

  def authorize_current_api_request!(authorization: nil, order_read_scope: nil,
    capability_discriminator: nil)
    entry = api_authorization_entry
    raise Pundit::AuthorizationNotPerformedError, "public ingress cannot authorize a protected resource" unless entry.protected?

    # Authentication callbacks establish a sealed principal after Rails has
    # already constructed the controller. Pundit memoizes its context, so reset
    # it at this exact hand-off to prevent a pre-authentication nil principal
    # from surviving into the policy decision.
    pundit_reset!
    request_record = Api::V1::AuthorizationRequest.new(
      entry:,
      principal: api_authorization_principal,
      authorization:,
      order_read_scope:,
      capability_discriminator:,
      # Only router-bound identifiers participate here. Query/body fields with
      # the same names are untrusted input and must neither grant nor deny.
      brand_id: request.path_parameters[:brand_id],
      branch_id: request.path_parameters[:branch_id]
    )
    @current_api_authorization_request = request_record
    ActiveSupport::Notifications.instrument(
      "after_four.api_authorization.policy",
      controller_path:, action: action_name, policy_class: entry.policy_class.name,
      policy_action: request_record.policy_action
    ) do
      authorize request_record, request_record.policy_action, policy_class: entry.policy_class
    end
    @current_api_authorization_scope = if entry.scope_required
      scope = policy_scope(request_record, policy_scope_class: entry.policy_class.const_get(:Scope))
      ActiveSupport::Notifications.instrument(
        "after_four.api_authorization.query_scope",
        controller_path:, action: action_name, policy_class: entry.policy_class.name
      )
      scope
    else
      request_record
    end
  end

  def deny_current_api_request!(capability_discriminator: @api_authorization_capability_discriminator)
    authorize_current_api_request!(capability_discriminator:)
  rescue Pundit::NotAuthorizedError
    mark_denied_api_scope! if api_authorization_entry.scope_required
    false
  end

  def mark_denied_api_scope!
    policy_scope(
      @current_api_authorization_request,
      policy_scope_class: api_authorization_entry.policy_class.const_get(:Scope)
    )
  rescue Pundit::NotAuthorizedError
    false
  end

  def api_authorization_entry
    @api_authorization_entry || Api::V1::ApiAuthorizationRegistry.fetch(
      controller_path,
      action_name
    )
  end

  def current_api_authorization_scope
    @current_api_authorization_scope
  end

  def api_authorization_principal
    return current_platform_context if defined?(@current_platform_context) && current_platform_context
    return current_owner_context if defined?(@current_owner_context) && current_owner_context
    current_authorization_context if defined?(@current_authorization_context) && current_authorization_context
  end

  def authorize_authenticated_api_context!
    entry = api_authorization_entry
    return unless %w[identity_session owner_session platform_root_session].include?(entry.authentication)

    @current_api_authorization_scope = authorize_current_api_request!
    return unless entry.scope_required

    # Collection queries consume the principal only through the sealed Pundit
    # query scope. This preserves the existing Application contracts while
    # making policy_scope an effective input rather than an observational call.
    scoped_principal = current_api_authorization_scope.principal
    case entry.authentication
    when "identity_session"
      @current_authorization_context = scoped_principal
    when "owner_session"
      @current_owner_context = scoped_principal
      @current_authorization_context = scoped_principal if defined?(@current_authorization_context)
    when "platform_root_session"
      @current_platform_context = scoped_principal
    end
  end

  def verify_api_authorization!
    return unless api_authorization_entry.protected?

    verify_authorized
    verify_policy_scoped if api_authorization_entry.scope_required
  end

  def render_pundit_denial(_error)
    render_api_error(
      code: "forbidden",
      message: "Bạn không có quyền thực hiện thao tác này.",
      status: :forbidden
    )
  end
end
