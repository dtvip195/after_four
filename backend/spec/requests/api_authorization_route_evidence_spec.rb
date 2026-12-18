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
      .gsub(":operating_day", "2026-12-19")
      .gsub(%r{\*[^/()]+}, "unmatched")
      .gsub(%r{:[^/()]+}, M1_UUID)
  end

  def wrong_capability_params(entry)
    action = entry.action.to_s
    controller = entry.controller_path
    data = case [ controller, action ]
    when [ "api/v1/catalog_administration", "create_category" ]
      { code: "m1-category", name: "M1 Category", position: 0 }
    when [ "api/v1/catalog_administration", "update_category" ]
      { name: "M1 Category" }
    when [ "api/v1/catalog_administration", "transition_category" ]
      { action: "activate", reason: "M1 authorization evidence" }
    when [ "api/v1/catalog_administration", "create_product" ]
      { category_id: M1_UUID, code: "m1-product", name: "M1 Product", description: "M1" }
    when [ "api/v1/catalog_administration", "update_product" ]
      { name: "M1 Product" }
    when [ "api/v1/catalog_administration", "create_variant" ]
      { product_id: M1_UUID, code: "m1-variant", name: "M1 Variant", position: 0,
        customer_visible: true }
    when [ "api/v1/catalog_administration", "update_variant" ]
      { name: "M1 Variant" }
    when [ "api/v1/catalog_administration", "transition_variant" ]
      { action: "activate", reason: "M1 authorization evidence" }
    when [ "api/v1/catalog_administration", "create_modifier_group" ]
      { code: "m1-modifier-group", name: "M1 Modifier Group", position: 0,
        minimum_selections: 0, maximum_selections: 1 }
    when [ "api/v1/catalog_administration", "update_modifier_group" ]
      { name: "M1 Modifier Group" }
    when [ "api/v1/catalog_administration", "transition_modifier_group" ]
      { action: "activate", reason: "M1 authorization evidence" }
    when [ "api/v1/catalog_administration", "create_modifier_option" ]
      { modifier_group_id: M1_UUID, code: "m1-option", name: "M1 Option", position: 0 }
    when [ "api/v1/catalog_administration", "update_modifier_option" ]
      { name: "M1 Option" }
    when [ "api/v1/catalog_administration", "transition_modifier_option" ]
      { action: "activate", reason: "M1 authorization evidence" }
    when [ "api/v1/catalog_administration", "upsert_modifier_application" ]
      { modifier_group_id: M1_UUID, product_id: M1_UUID, variant_id: M1_UUID,
        enabled: true, position: 0 }
    when [ "api/v1/catalog_administration", "create_price" ]
      { variant_id: M1_UUID, amount_minor: "10000", effective_from: "2026-12-19T00:00:00Z" }
    when [ "api/v1/catalog_administration", "update_price" ]
      { amount_minor: "10000" }
    when [ "api/v1/catalog_administration", "upsert_assortment" ]
      { variant_id: M1_UUID, included: true, available: true, position: 0 }
    when [ "api/v1/catalog_administration", "submit_price" ],
      [ "api/v1/catalog_administration", "publish_price" ]
      nil
    when [ "api/v1/inventory", "create_material" ]
      { code: "m1-material", name: "M1 Material", material_kind: "ingredient", category: "general",
        base_unit: "g", purchase_unit: "g", purchase_to_base_factor: "1",
        provenance_classification: "internal", provenance_reference: "m1" }
    when [ "api/v1/inventory", "create_supplier" ]
      { code: "m1-supplier", name: "M1 Supplier", provenance_classification: "internal" }
    when [ "api/v1/inventory", "create_recipe" ]
      { catalog_variant_id: M1_UUID, yield_quantity: "1", yield_unit: "portion",
        servings_yield: "1", evidence_reference: "m1", components: [] }
    when [ "api/v1/inventory", "submit_recipe" ], [ "api/v1/inventory", "approve_recipe" ]
      {}
    when [ "api/v1/inventory", "activate_recipe" ]
      { effective_at: "2026-12-19T00:00:00Z" }
    when [ "api/v1/inventory", "receive_goods" ]
      { supplier_id: M1_UUID, lines: [] }
    when [ "api/v1/inventory", "create_stocktake" ]
      { lines: [] }
    when [ "api/v1/inventory", "post_stocktake" ]
      { reason: "M1 authorization evidence" }
    when [ "api/v1/inventory", "record_waste" ]
      { material_id: M1_UUID, quantity: "1", unit: "g", reason_code: "m1",
        explanation: "M1 authorization evidence" }
    when [ "api/v1/customers", "update" ]
      { display_name: "M1 Customer" }
    when [ "api/v1/customers", "open_privacy_case" ]
      { request_type: "access" }
    when [ "api/v1/customers", "decide_privacy_case" ]
      { decision: "approved", verification_state: "verified", reason: "M1 authorization evidence" }
    when [ "api/v1/customers", "anonymize" ]
      { privacy_case_id: M1_UUID, reason: "M1 authorization evidence" }
    when [ "api/v1/customers", "associate_order" ]
      { customer_id: M1_UUID }
    when [ "api/v1/loyalty", "redeem" ]
      { customer_id: M1_UUID, points: 1 }
    when [ "api/v1/loyalty", "request_adjustment" ]
      { points_delta: 1, reason: "M1 authorization evidence" }
    when [ "api/v1/loyalty", "decide_adjustment" ]
      { decision: "approved" }
    when [ "api/v1/payment_operations", "record_customer_claim" ],
      [ "api/v1/payment_operations", "record_bank_observation" ]
      { amount: "100", currency_code: "VND", external_reference: "m1-reference",
        evidence_digest: "m1-digest", observed_at: "2026-12-19T00:00:00Z" }
    when [ "api/v1/payment_operations", "approve_reconciliation" ]
      nil
    when [ "api/v1/payment_operations", "reject_reconciliation" ],
      [ "api/v1/payment_operations", "reopen_reconciliation" ]
      { reason_code: "m1" }
    when [ "api/v1/payment_operations", "request_refund" ]
      { amount: "100" }
    when [ "api/v1/payment_operations", "approve_refund" ]
      nil
    when [ "api/v1/payment_operations", "execute_refund" ]
      { evidence_digest: "m1-digest", external_reference: "m1-reference" }
    when [ "api/v1/payment_operations", "fail_refund_execution" ]
      { reason_code: "m1" }
    when [ "api/v1/cash_sessions", "force_close" ]
      { actual_amount: "0", reason: "M1 authorization evidence" }
    when [ "api/v1/cash_sessions", "dispose" ]
      { classification: "cash_shortage", reason: "M1 authorization evidence" }
    when [ "api/v1/cash_sessions", "authorize_movement" ]
      { movement_type: "adjustment", direction: "out", amount: "1",
        source_classification: "cash", reason: "M1 authorization evidence",
        evidence_digest: "m1-digest" }
    when [ "api/v1/daily_closings", "finalize" ]
      nil
    when [ "api/v1/mobile_command_reconciliations", "create" ]
      { commands: [
        { operation: "order.create", intent_id: "m1-route-evidence",
          idempotency_key: "m1-route-evidence-0001",
          target: { kind: "branch", branch_id: M1_UUID } }
      ] }
    else
      nil
    end
    data.nil? ? {} : { data: data }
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
    next if route.verb.split("|").first.casecmp?("GET")
    wrong_capability_id = ApiAuthorizationRouteEvidence.identifier(
      controller_path: entry.controller_path, action: entry.action, category: "wrong_capability"
    )
    it ApiAuthorizationRouteEvidence.description(
      controller_path: entry.controller_path, action: entry.action, category: "wrong_capability"
    ) do
      context = trusted_workforce_context
      controller_class = "#{entry.controller_path.camelize}Controller".constantize
      authorization_boundary_reached = false
      allow_any_instance_of(controller_class).to receive(:authorize_current_api_request!).and_wrap_original do |original, *args, **kwargs|
        authorization_boundary_reached = true
        kwargs.empty? ? original.call(*args) : original.call(*args, **kwargs)
      end
      if controller_class.private_method_defined?(:establish_order_read_scope!)
        allow_any_instance_of(controller_class).to receive(:establish_order_read_scope!).and_return(true)
      end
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
        params: wrong_capability_params(entry).merge(
          entry.action.to_s == "finalize" && entry.controller_path == "api/v1/daily_closings" ?
            { operating_day: "2026-12-19" } : {}
        ),
        headers: {
          "Cookie" => "#{Rails.configuration.x.identity.session_cookie_name}=m1-evidence",
          "Origin" => Rails.configuration.x.identity.browser_origin,
          "If-Match" => %Q("v1"),
          "Idempotency-Key" => "m1-route-evidence-#{entry.action.ljust(16, "0")}"[0, 32]
        },
        as: :json
      )

      expect(authorization_boundary_reached).to be(true), response.body
      # Some protected commands deliberately conceal a resource or fail closed
      # when an audited dependency is unavailable.  The assertion is made only
      # after proving the request reached the real Pundit boundary, so malformed
      # requests cannot satisfy route-level wrong-capability evidence.
      expect(response.status).to be_in([ 403, 404, 503 ]), response.body
      expect(response.parsed_body.dig("error", "code")).to be_in(
        %w[forbidden resource_not_found service_unavailable]
      ), response.body
    end
  end
end
