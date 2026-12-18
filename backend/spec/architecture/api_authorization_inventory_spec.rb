require "rails_helper"
require "open3"

RSpec.describe "API authorization inventory" do
  subject(:inventory) do
    YAML.safe_load_file(Rails.root.join("config/api_authorization.yml")).fetch("controllers")
  end

  let(:api_routes) do
    Rails.application.routes.routes.filter_map do |route|
      controller = route.defaults[:controller].to_s
      next unless controller.start_with?("api/v1/")

      [ controller, route.defaults[:action].to_s ]
    end
  end

  it "covers every live API route exactly and contains no stale action" do
    declared = inventory.flat_map do |controller, definition|
      definition.fetch("actions").keys.map { |action| [ controller, action ] }
    end

    expect(api_routes.length).to eq(241)
    expect(api_routes.uniq).to eq(api_routes)
    expect(declared).to contain_exactly(*api_routes)
  end

  it "records the reviewed protected and narrow ingress totals" do
    actions = inventory.values.flat_map { |definition| definition.fetch("actions").values }
    public_actions, protected_actions = actions.partition { |definition| definition.key?("public_reason") }

    expect(protected_actions.length).to eq(216)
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
