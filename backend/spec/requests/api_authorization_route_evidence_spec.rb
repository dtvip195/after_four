require "rails_helper"
require "set"
require Rails.root.join("lib/api_authorization_route_evidence")

# This file is deliberately route-driven.  The examples are generated from the
# live Rails route set rather than from the authorization manifest so that a
# newly-added route cannot silently inherit a controller-wide evidence claim.
RSpec.describe "API authorization route evidence", type: :request do
  M1_UUID = "00000000-0000-4000-8000-000000000001"
  AUTHENTICATION_WRITE_TABLES = %w[
    authentication_sessions owner_authentication_sessions platform_root_authentication_sessions
    platform_root_device_proofs audit_events platform_administration_events
  ].freeze
  ROUTE_EVIDENCE_EXECUTED = Set.new
  WRONG_CAPABILITY_CONTRACT = YAML.safe_load_file(
    Rails.root.join("config/api_authorization_route_evidence.yml")
  ).fetch("route_evidence").fetch("wrong_capability_contract").freeze

  around do |example|
    example.run
  ensure
    evidence_id = example.metadata[:route_evidence_id]
    ROUTE_EVIDENCE_EXECUTED << evidence_id if evidence_id
  end

  def concrete_path(route, brand_id: M1_UUID, branch_id: M1_UUID)
    route.path.spec.to_s
      .sub("(.:format)", "")
      .gsub(":operating_day", "2026-12-19")
      .gsub(%r{\*[^/()]+}, "unmatched")
      .gsub(":brand_id", brand_id)
      .gsub(":branch_id", branch_id)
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

  def wrong_capability_for(entry)
    expected_capability = entry.expected_capability.to_s
    if entry.authentication == "brand_authorization"
      expected_capability == "catalog.read" ? "catalog.product.manage" : "catalog.read"
    else
      expected_capability == "pos.orders.read" ? "pos.payments.read" : "pos.orders.read"
    end
  end

  def real_wrong_capability_fixture(entry)
    brand = create(:brand_record, platform_status: "active")
    branch = create(:branch_record, brand:, platform_status: "active")
    password = "M1 real authorization password"
    user = create(
      :identity_user_record,
      brand_id: brand.id,
      username: "m1-route-evidence-#{SecureRandom.hex(6)}",
      password:,
      password_confirmation: password
    )
    membership = create_permission_profile_membership(user:, branch:)
    grant_permission_profile_capability(
      membership:,
      capability: wrong_capability_for(entry)
    )

    post "/api/v1/auth/session",
      params: { brand_id: brand.id, username: user.username, password: },
      headers: { "Origin" => "http://localhost:5173" },
      as: :json
    expect(response).to have_http_status(:created), response.body

    cookie = response.headers.fetch("Set-Cookie").split(";", 2).first
    csrf = response.parsed_body.dig("session", "csrf_token")
    select_permission_profile_branch(membership:, csrf_token: csrf, cookie:)

    { brand_id: brand.id, branch_id: branch.id, cookie:, csrf: }
  end

  def replace_branch_parameters(value, branch_id)
    case value
    when Hash
      value.transform_keys(&:to_s).transform_values do |nested_value|
        replace_branch_parameters(nested_value, branch_id)
      end.tap do |hash|
        hash["branch_id"] = branch_id if hash.key?("branch_id")
      end
    when Array
      value.map { |nested_value| replace_branch_parameters(nested_value, branch_id) }
    else
      value
    end
  end

  def perform_without_domain_mutation(method, path, **options)
    writes = []
    subscriber = lambda do |_name, _started, _finished, _unique_id, payload|
      sql = payload[:sql].to_s
      sql.scan(/\b(?:INSERT\s+INTO|UPDATE|DELETE\s+FROM)\s+(?:"?public"?\.)?"?([a-z0-9_]+)"?/i) do |match|
        writes << match.first unless AUTHENTICATION_WRITE_TABLES.include?(match.first.downcase)
      end
    end
    ActiveSupport::Notifications.subscribed(subscriber, "sql.active_record") do
      public_send(method, path, **options)
    end
    expect(writes).to be_empty,
      "wrong-capability request mutated domain tables: #{writes.uniq.sort.inspect}"
  end

  def assert_wrong_capability_evidence!(policy_boundary_reached:, status:, error_code:)
    expect(policy_boundary_reached).to be(true)
    expect(status).to be_in(WRONG_CAPABILITY_CONTRACT.fetch("allowed_statuses"))
    if status == WRONG_CAPABILITY_CONTRACT.fetch("hidden_status")
      # Collection and object routes intentionally conceal absent resources.
      # A hidden 404 is accepted only after the real Pundit boundary fired and
      # only with the canonical resource_not_found contract; it is not accepted
      # as a substitute for an unauthenticated or unexecuted policy check.
      expect(error_code).to eq(WRONG_CAPABILITY_CONTRACT.fetch("hidden_error_code"))
    else
      expect(error_code).to eq(WRONG_CAPABILITY_CONTRACT.fetch("visible_error_code"))
    end
  end

  it "does not accept evidence that bypasses the Pundit policy boundary" do
    expect {
      assert_wrong_capability_evidence!(
        policy_boundary_reached: false,
        status: 403,
        error_code: "forbidden"
      )
    }.to raise_error(RSpec::Expectations::ExpectationNotMetError)
  end

  route_evidence_inventory = Rails.application.routes.routes.filter_map do |route|
    controller = route.defaults[:controller].to_s
    next unless controller.start_with?("api/v1/")
    next if controller == "api/v1/platform_root_e2e"

    entry = Api::V1::ApiAuthorizationRegistry.fetch(controller, route.defaults[:action])
    [ route, entry ] if entry.protected?
  end

  route_evidence_inventory.each do |route, entry|
    it ApiAuthorizationRouteEvidence.description(
      controller_path: entry.controller_path, action: entry.action, category: "unauthenticated"
    ), route_evidence_id: ApiAuthorizationRouteEvidence.identifier(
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
    it ApiAuthorizationRouteEvidence.description(
      controller_path: entry.controller_path, action: entry.action, category: "wrong_capability"
    ), route_evidence_id: ApiAuthorizationRouteEvidence.identifier(
      controller_path: entry.controller_path, action: entry.action, category: "wrong_capability"
    ) do
      fixture = real_wrong_capability_fixture(entry)
      policy_boundary_reached = false
      subscriber = lambda do |name, _started, _finished, _unique_id, payload|
        policy_boundary_reached = true if name == "after_four.api_authorization.policy" &&
          payload[:policy_class] == entry.policy_class.name &&
          payload[:policy_action].to_s == "#{entry.action}?"
      end

      method = route.verb.split("|").first.downcase
      request_params = replace_branch_parameters(
        wrong_capability_params(entry), fixture.fetch(:branch_id)
      ).merge(
          entry.action.to_s == "finalize" && entry.controller_path == "api/v1/daily_closings" ?
            { operating_day: "2026-12-19" } : {}
        )
      request_headers = {
        "Cookie" => fixture.fetch(:cookie),
        "Origin" => Rails.configuration.x.identity.browser_origin,
        "X-CSRF-Token" => fixture.fetch(:csrf),
        "If-Match" => %Q("v1"),
        "Idempotency-Key" => "m1-route-evidence-#{entry.action.ljust(16, "0")}"[0, 32]
      }
      request_options = {
        params: request_params,
        headers: request_headers
      }
      request_options[:as] = :json unless method == "get"
      ActiveSupport::Notifications.subscribed(subscriber, "after_four.api_authorization.policy") do
        perform_without_domain_mutation(
          method,
          concrete_path(route, **fixture.slice(:brand_id, :branch_id)),
          **request_options
        )
      end

      assert_wrong_capability_evidence!(
        policy_boundary_reached:,
        status: response.status,
        error_code: response.parsed_body.dig("error", "code")
      )
    end
  end

  after(:context) do
    manifest = YAML.safe_load_file(
      Rails.root.join("config/api_authorization_route_evidence.yml")
    ).fetch("route_evidence").fetch("routes")
    expected = manifest.values.flat_map do |declaration|
      declaration.values_at("unauthenticated", "wrong_capability").filter_map do |category|
        category && category.fetch("id")
      end
    end
    expect(ROUTE_EVIDENCE_EXECUTED).to match_array(expected)
  end
end
