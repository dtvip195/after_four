require "rails_helper"

RSpec.describe "POS authorization dependency and activation boundaries" do
  let(:backend_root) { Rails.root }
  let(:production_files) do
    Dir[backend_root.join("{app,config,lib}/**/*.rb")].sort
  end

  it "keeps the new Domain and Application files framework-independent" do
    domain_files = Dir[backend_root.join("app/contexts/identity/domain/**/*.rb")]
    new_application_files = Dir[backend_root.join("app/contexts/{identity,organization}/application/**/*.rb")]

    domain_files.each do |path|
      source = File.read(path)
      expect(source).not_to match(/\b(?:ActiveRecord|ActionController|Pundit|Rails|Infrastructure)::?\b/), path
    end

    new_application_files.each do |path|
      source = File.read(path)
      expect(source).not_to match(/\b(?:ActiveRecord|ActionController|Pundit|Rails|Infrastructure)::?\b/), path
    end
  end

  it "keeps cross-context access on the Organization Application contract" do
    adapter_path = backend_root.join(
      "app/contexts/identity/infrastructure/adapters/organization_branch_scope_adapter.rb"
    )
    source = File.read(adapter_path)

    expect(source).to include("Organization::Application::Contracts")
    expect(source).not_to include("Organization::Infrastructure")
  end

  it "registers business authorization only in the Identity composition root" do
    references = references_to("AuthorizeBusinessOperation")
    expected_definition = backend_root.join(
      "app/contexts/identity/application/use_cases/authorize_business_operation.rb"
    ).to_s
    expected_composition = backend_root.join("app/composition/identity_composition.rb").to_s

    expect(references.keys.sort).to eq([ expected_composition, expected_definition ].sort)
  end

  it "limits implemented evidence Interfaces to their exact Identity Infrastructure adapters" do
    implemented_ports = {
      "RoleAssignmentReader" => "active_record_role_assignment_reader.rb",
      "UserEmployeeLinkReader" => "active_record_user_employee_link_reader.rb",
      "SessionMfaAssurance" => "active_record_session_mfa_assurance.rb"
    }

    implemented_ports.each do |constant_name, adapter_name|
      adapter_references = references_to(constant_name).select do |path, _lines|
        path.include?("/infrastructure/")
      end
      expect(adapter_references.keys).to include(
        backend_root.join("app/contexts/identity/infrastructure/adapters/#{adapter_name}").to_s
      )
      expect(adapter_references.keys).to all(include("/app/contexts/identity/infrastructure/"))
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
    ].map { |path| backend_root.join(path).to_s }

    expect(consumers.sort).to eq(expected.sort)
  end

  it "does not expose a production consumer of policy allow evidence" do
    references = references_to("ALLOW_IN_POLICY")
    expected_policy = backend_root.join(
      "app/contexts/identity/domain/policies/pos_capability_policy.rb"
    ).to_s
    expected_use_case = backend_root.join(
      "app/contexts/identity/application/use_cases/authorize_business_operation.rb"
    ).to_s

    expect(references.keys.sort).to eq([ expected_policy, expected_use_case ].sort)
  end

  it "eager-loads without activating the module" do
    expect { Rails.application.eager_load! }.not_to raise_error
    expect(references_to("AuthorizeBusinessOperation").keys.length).to eq(2)
  end

  def references_to(text)
    production_files.each_with_object({}) do |path, found|
      source_lines = File.readlines(path)
      lines = source_lines.each_index.select { |index| source_lines[index].include?(text) }
      found[path] = lines.map { |index| index + 1 } unless lines.empty?
    end
  end
end
