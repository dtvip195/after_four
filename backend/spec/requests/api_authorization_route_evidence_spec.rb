require "rails_helper"
require Rails.root.join("lib/api_authorization_route_evidence")

# This file is deliberately route-driven.  The examples are generated from the
# live Rails route set rather than from the authorization manifest so that a
# newly-added route cannot silently inherit a controller-wide evidence claim.
RSpec.describe "API authorization route evidence", type: :request do
  M1_UUID = "00000000-0000-4000-8000-000000000001"

  def concrete_path(route)
    route.path.spec.to_s
      .sub("(.:format)", "")
      .gsub(%r{\*[^/()]+}, "unmatched")
      .gsub(%r{:[^/()]+}, M1_UUID)
  end

  def api_routes
    Rails.application.routes.routes.filter_map do |route|
      controller = route.defaults[:controller].to_s
      next unless controller.start_with?("api/v1/")

      entry = Api::V1::ApiAuthorizationRegistry.fetch(controller, route.defaults[:action])
      [ route, entry ] if entry.protected?
    end
  end

  def trusted_workforce_context
    Identity::Application::Contracts::TrustedAuthorizationContext.__send__(
      :issue_from_verified_actor,
      Identity::Application::Contracts::BrandAuthenticatedActor.new(
        user_id: "00000000-0000-4000-8000-000000000010",
        brand_id: "00000000-0000-4000-8000-000000000011",
        branch_id: "00000000-0000-4000-8000-000000000012",
        workforce_branch_membership_id: "00000000-0000-4000-8000-000000000013",
        session_id: "00000000-0000-4000-8000-000000000014",
        security_version: 1
      )
    )
  end

  def wrong_capability_for(entry)
    if entry.authentication == "brand_authorization"
      entry.expected_capability == "catalog.read" ? "catalog.product.manage" : "catalog.read"
    else
      entry.expected_capability == "pos.orders.read" ? "pos.payments.read" : "pos.orders.read"
    end
  end

  def wrong_business_authorization(capability)
    authorization = Identity::Application::Contracts::BusinessAuthorization.__send__(
      :issue,
      user_id: "00000000-0000-4000-8000-000000000010",
      session_id: "00000000-0000-4000-8000-000000000014",
      brand_id: "00000000-0000-4000-8000-000000000011",
      branch_id: "00000000-0000-4000-8000-000000000012",
      capability: Identity::Domain::ValueObjects::PosCapability.resolve(capability),
      authority_kind: :permission_profile,
      membership_id: "00000000-0000-4000-8000-000000000013",
      granted_capabilities: [ capability ],
      employee_id: nil,
      evaluated_at: Time.current,
      assurance_reference: "m1-evidence",
      correlation_reference: "00000000-0000-4000-8000-000000000015",
      role_key: "staff"
    )
    Identity::Application::Contracts::BusinessAuthorizationResult.allowed(authorization)
  end

  def wrong_brand_authorization(capability)
    authorization = Identity::Application::Contracts::BrandAuthorization.__send__(
      :issue,
      user_id: "00000000-0000-4000-8000-000000000010",
      session_id: "00000000-0000-4000-8000-000000000014",
      brand_id: "00000000-0000-4000-8000-000000000011",
      capability: Identity::Domain::ValueObjects::BrandCapability.resolve(capability),
      membership_id: "00000000-0000-4000-8000-000000000013",
      evaluated_at: Time.current,
      assurance_reference: "m1-evidence",
      correlation_reference: "00000000-0000-4000-8000-000000000015"
    )
    Identity::Application::Contracts::BrandAuthorizationResult.allowed(authorization)
  end

  route_evidence_inventory = Rails.application.routes.routes.filter_map do |route|
    controller = route.defaults[:controller].to_s
    next unless controller.start_with?("api/v1/")

    entry = Api::V1::ApiAuthorizationRegistry.fetch(controller, route.defaults[:action])
    [ route, entry ] if entry.protected?
  end

  route_evidence_inventory.each do |route, entry|
    route_key = "#{entry.controller_path}##{entry.action}"
    evidence_id = ApiAuthorizationRouteEvidence.identifier(
      controller_path: entry.controller_path, action: entry.action, category: "unauthenticated"
    )

    it ApiAuthorizationRouteEvidence.description(
      controller_path: entry.controller_path, action: entry.action, category: "unauthenticated"
    ) do
      method = route.verb.split("|").first.downcase
      public_send(method, concrete_path(route), as: :json)

      # Session-bound mutations may reject a missing CSRF proof before session
      # authentication.  Both outcomes are authentication failures, never a
      # successful controller or query execution.
      expect(response.status).to be_in([ 401, 422 ]), response.body
    end

    next unless %w[business_authorization brand_authorization].include?(entry.authentication)
    next unless route.verb.split("|").first.casecmp?("GET")

    wrong_capability_id = ApiAuthorizationRouteEvidence.identifier(
      controller_path: entry.controller_path, action: entry.action, category: "wrong_capability"
    )
    it ApiAuthorizationRouteEvidence.description(
      controller_path: entry.controller_path, action: entry.action, category: "wrong_capability"
    ) do
      context = trusted_workforce_context
      authentication_use_case = instance_double(
        "Identity::Application::UseCases::AuthenticateSession",
        call: context
      )
      allow(IdentityComposition).to receive(:authenticate_session_use_case)
        .and_return(authentication_use_case)
      allow(IdentityComposition).to receive(:validate_session_use_case)
        .and_return(authentication_use_case)
      allow_any_instance_of(Identity::Infrastructure::Adapters::BrandSessionStore)
        .to receive(:verify_csrf).and_return(true)
      if entry.authentication == "brand_authorization"
        allow(IdentityComposition).to receive(:brand_authorization_use_case)
          .and_return(
            instance_double(
              "Identity::Application::UseCases::AuthorizeBrandOperation",
              call: wrong_brand_authorization(wrong_capability_for(entry))
            )
          )
      else
        allow(IdentityComposition).to receive(:business_authorization_use_case)
          .and_return(
            instance_double(
              "AccessControl::Application::UseCases::AuthorizeBranchOperation",
              call: wrong_business_authorization(wrong_capability_for(entry))
            )
          )
      end

      method = route.verb.split("|").first.downcase
      public_send(
        method,
        concrete_path(route),
        headers: {
          "Cookie" => "#{Rails.configuration.x.identity.session_cookie_name}=m1-evidence",
          "Origin" => Rails.configuration.x.identity.browser_origin
        },
        as: :json
      )

      # Order-visibility adapters may fail closed as service-unavailable before
      # Pundit receives a malformed capability; 503 is still a denial and must
      # never expose a resource or execute the business operation.
      expect(response.status).to be_in([ 403, 404, 503 ]), response.body
    end
  end
end
