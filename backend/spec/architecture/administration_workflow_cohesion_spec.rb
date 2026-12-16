require "spec_helper"
require "pathname"

RSpec.describe "administration workflow cohesion" do
  let(:application_root) { Pathname.new(__dir__).join("../../app").expand_path }

  it "keeps Owner administration families out of the workflow composition shell" do
    workflow = application_root.join(
      "contexts/identity/application/workflows/owner_administration_workflow.rb"
    )
    branch_operations = workflow.sub_ext("").join("branch_and_integration_operations.rb")
    workforce_operations = workflow.sub_ext("").join("workforce_operations.rb")

    expect(workflow.readlines.length).to be < 300
    expect(workflow.read).to include(
      "include BranchAndIntegrationOperations",
      "include WorkforceOperations"
    )
    expect(branch_operations.read).to include(
      "def integration_status", "def configure_branch", "def growth_overview"
    )
    expect(workforce_operations.read).to include(
      "def invite_workforce", "def transition_workforce", "def issue_workforce_recovery"
    )
  end

  it "keeps Platform directory and support families out of the workflow composition shell" do
    workflow = application_root.join(
      "contexts/platform/administration/application/workflows/administration_workflow.rb"
    )
    directory_operations = workflow.sub_ext("").join("directory_operations.rb")
    support_operations = workflow.sub_ext("").join("support_access_operations.rb")

    expect(workflow.readlines.length).to be < 250
    expect(workflow.read).to include(
      "include DirectoryOperations",
      "include SupportAccessOperations"
    )
    expect(directory_operations.read).to include(
      "def create_brand", "def update_owner_identity", "def list_accounts"
    )
    expect(support_operations.read).to include(
      "def request_support_access", "def activate_support_access", "def revoke_support_access"
    )
  end
end
