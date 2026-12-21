require "rails_helper"

RSpec.describe "POS authorization dependency and activation boundaries" do
  let(:backend_root) { Rails.root }
  let(:production_files) do
    Dir[backend_root.join("{app,config,lib}/**/*.rb")].sort
  end

  it "keeps the new Domain and Application files framework-independent" do
    domain_files = Dir[backend_root.join("app/contexts/identity/domain/**/*.rb")]
    new_application_files = Dir[
      backend_root.join("app/contexts/{identity,brand_management}/application/**/*.rb")
    ]

    domain_files.each do |path|
      source = File.read(path)
      expect(source).not_to match(/\b(?:ActiveRecord|ActionController|Pundit|Rails|Infrastructure)::?\b/), path
    end

    new_application_files.each do |path|
      source = File.read(path)
      expect(source).not_to match(/\b(?:ActiveRecord|ActionController|Pundit|Rails|Infrastructure)::?\b/), path
    end
  end

  it "keeps cross-context access on the Brand Management Application contract" do
    adapter_path = backend_root.join(
      "app/contexts/identity/infrastructure/adapters/brand_branch_scope_adapter.rb"
    )
    source = File.read(adapter_path)

    expect(source).to include("BrandManagement::Application::Contracts")
    expect(source).not_to include("BrandManagement::Infrastructure")
  end

  it "registers Branch operation authorization only in the Access Control composition root" do
    references = references_to("AuthorizeBranchOperation")
    expected_definition = backend_root.join(
      "app/contexts/access_control/application/use_cases/authorize_branch_operation.rb"
    ).to_s
    expected_composition = backend_root.join("app/composition/access_control_composition.rb").to_s

    expect(references.keys.sort).to eq([ expected_composition, expected_definition ].sort)
  end

  it "has no production reference to superseded Role or workforce MFA authority ports" do
    %w[RoleAssignmentReader SessionMfaAssurance].each do |constant_name|
      expect(references_to(constant_name)).to be_empty
    end
  end

  it "limits production activation to the exact approved authorization consumers" do
    activation_files = production_files.select do |path|
      path.include?("/app/controllers/") ||
        path.include?("/app/policies/") ||
        path.include?("/app/jobs/") ||
        path.include?("/config/initializers/") ||
        path.end_with?("/config/routes.rb")
    end
    authorization_consumer = /BusinessAuthorizationRequest|business_authorization_use_case|PosCapability/
    consumers = activation_files.select { |path| File.read(path).match?(authorization_consumer) }
    expected = %w[
      app/controllers/concerns/catalog_administration_authorization.rb
      app/controllers/concerns/pos_business_authorization.rb
      app/controllers/api/v1/catalog_controller.rb
      app/controllers/api/v1/orders_controller.rb
      app/controllers/api/v1/payments_controller.rb
      app/controllers/api/v1/payment_operations_controller.rb
      app/controllers/api/v1/preparation_dispatches_controller.rb
      app/controllers/api/v1/preparation_tickets_controller.rb
      app/controllers/api/v1/branch_availability_controller.rb
      app/controllers/api/v1/mobile_command_reconciliations_controller.rb
      app/controllers/api/v1/preparation_handoffs_controller.rb
      app/controllers/api/v1/print_jobs_controller.rb
      app/controllers/api/v1/operational_streams_controller.rb
      app/controllers/api/v1/operational_anomalies_controller.rb
    ].map { |path| backend_root.join(path).to_s }

    expect(consumers.sort).to eq(expected.sort)
  end

  it "does not expose superseded policy allow evidence" do
    expect(references_to("ALLOW_IN_POLICY")).to be_empty
  end

  it "eager-loads with one Access Control definition and one composition registration" do
    expect { Rails.application.eager_load! }.not_to raise_error
    expect(references_to("AuthorizeBranchOperation").keys.length).to eq(2)
  end

  def references_to(text)
    production_files.each_with_object({}) do |path, found|
      source_lines = File.readlines(path)
      lines = source_lines.each_index.select { |index| source_lines[index].include?(text) }
      found[path] = lines.map { |index| index + 1 } unless lines.empty?
    end
  end
end
