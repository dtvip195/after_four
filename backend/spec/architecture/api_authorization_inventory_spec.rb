require "rails_helper"
require "open3"
require Rails.root.join("lib/api_authorization_route_evidence")

RSpec.describe "API authorization inventory" do
  subject(:inventory) do
    YAML.safe_load_file(Rails.root.join("config/api_authorization.yml")).fetch("controllers")
  end

  let(:api_routes) do
    Rails.application.routes.routes.filter_map do |route|
      controller = route.defaults[:controller].to_s
      next unless controller.start_with?("api/v1/")
      next if controller == "api/v1/platform_root_e2e"
      next if controller == "api/v1/platform_root_e2e"

      [ controller, route.defaults[:action].to_s ]
    end
  end

  it "covers every live API route exactly and contains no stale action" do
    declared = inventory.flat_map do |controller, definition|
      definition.fetch("actions").keys.map { |action| [ controller, action ] }
    end

    expect(api_routes.length).to eq(244)
    expect(api_routes.uniq).to eq(api_routes)
    expect(declared).to contain_exactly(*api_routes)
  end

  it "records the reviewed protected and narrow ingress totals" do
    actions = inventory.values.flat_map { |definition| definition.fetch("actions").values }
    public_actions, protected_actions = actions.partition { |definition| definition.key?("public_reason") }

    expect(protected_actions.length).to eq(219)
    expect(public_actions.length).to eq(25)
    expect(public_actions).to all(include("public_reason"))
  end

  it "maps every protected action to a resource-specific policy action" do
    inventory.each_value do |definition|
      definition.fetch("actions").each do |action, action_definition|
        next if action_definition.key?("public_reason")

        policy_class = definition.fetch("policy").constantize
        expect(policy_class.instance_methods).to include("#{action}?".to_sym),
          "#{policy_class} must define #{action}?"
      end
    end
  end

  it "documents a narrow reason for every non-session ingress" do
    inventory.each do |controller, definition|
      definition.fetch("actions").each do |action, action_definition|
        next unless action_definition.key?("public_reason")

        expect(action_definition.fetch("public_reason")).to be_present
      end
    end
  end

  it "binds every controller and public authentication model to concrete test evidence" do
    evidence = YAML.safe_load_file(
      Rails.root.join("config/api_authorization_test_evidence.yml")
    )
    expect(evidence.fetch("version")).to eq(1)
    expect(evidence.fetch("controller_suites").keys).to contain_exactly(*inventory.keys)
    public_authentication = inventory.values.flat_map do |definition|
      definition.fetch("actions").values.filter_map do |action|
        action.fetch("authentication") if action.key?("public_reason")
      end
    end.uniq
    expect(evidence.fetch("public_security_models").keys)
      .to contain_exactly(*public_authentication)
  end

  it "binds every protected route/action to route-specific request and query evidence" do
    document = YAML.safe_load_file(
      Rails.root.join("config/api_authorization_route_evidence.yml")
    )
    route_evidence = document.fetch("route_evidence").fetch("routes")
    protected_routes = Rails.application.routes.routes.filter_map do |route|
      controller = route.defaults[:controller].to_s
      next unless controller.start_with?("api/v1/")
      next if controller == "api/v1/platform_root_e2e"

      entry = Api::V1::ApiAuthorizationRegistry.fetch(controller, route.defaults[:action])
      next unless entry.protected?

      [ "#{controller}##{route.defaults[:action]}", route, entry ]
    end
    expect(route_evidence.keys).to contain_exactly(*protected_routes.map(&:first).uniq)

    ids = []
    protected_routes.each do |route_key, route, entry|
      declaration = route_evidence.fetch(route_key)
      expect(declaration.fetch("unauthenticated")).to include("id", "example")
      ids << declaration.fetch("unauthenticated").fetch("id")

      if %w[business_authorization brand_authorization].include?(entry.authentication) &&
          route.verb.split("|").first.casecmp?("GET")
        expect(declaration.fetch("wrong_capability")).to include("id", "example")
        ids << declaration.fetch("wrong_capability").fetch("id")
      end

      if entry.scope_required
        scope_evidence = declaration.fetch("query_scope")
        expect(scope_evidence.fetch("status")).to eq("connected")
        expect(scope_evidence.fetch("execution")).to eq("query")
        expect(scope_evidence).to include("spec", "example", "id")
        ids << scope_evidence.fetch("id")
      end
    end
    expect(ids).to all(be_a(String))
    expect(ids).to eq(ids.uniq)
    expect(ids).not_to include(a_string_matching(/policy_action_matrix|policy_scope_matrix|unauthenticated_route_matrix/))
  end

  it "rejects stale or missing route evidence keys" do
    expect {
      ApiAuthorizationRouteEvidence.validate_route_keys!(
        declared: [ "api/v1/orders#show", "api/v1/stale#index" ],
        expected: [ "api/v1/orders#show", "api/v1/orders#index" ]
      )
    }.to raise_error(ArgumentError, /missing=.*orders#index.*stale=.*stale#index/)
  end

  it "rejects duplicate, generic and untied evidence IDs" do
    expect {
      ApiAuthorizationRouteEvidence.validate_unique_ids!([ "orders.show", "orders.show" ])
    }.to raise_error(ArgumentError, /orders.show/)
    expect {
      ApiAuthorizationRouteEvidence.validate_specific_example!(
        id: "orders.show",
        example: "policy_action_matrix"
      )
    }.to raise_error(ArgumentError, /generic/)
    expect {
      ApiAuthorizationRouteEvidence.validate_specific_example!(
        id: "orders.show",
        example: "M1 evidence orders.index"
      )
    }.to raise_error(ArgumentError, /stable ID/)
  end

  it "rejects duplicate live route aliases unless they are explicitly reconciled" do
    route_class = Struct.new(:defaults, :path)
    path_class = Struct.new(:spec)
    first = route_class.new(
      { controller: "api/v1/orders", action: "index" }, path_class.new("/api/v1/orders")
    )
    second = route_class.new(
      { controller: "api/v1/orders", action: "index" },
      path_class.new("/api/v1/brands/:brand_id/orders")
    )

    expect {
      ApiAuthorizationRouteEvidence.validate_route_aliases!([ first, second ])
    }.to raise_error(ArgumentError, /duplicate live route aliases/)
  end

  it "keeps the expanded route matrix byte-for-byte reproducible" do
    command = [
      Rails.root.join("script/api_authorization_matrix").to_s,
      "--check",
      Rails.root.join("../docs/architecture/generated/api_authorization_route_matrix.md").to_s
    ]
    _stdout, stderr, status = Open3.capture3(*command)
    expect(status).to be_success, stderr
  end
end
