require "rails_helper"

RSpec.describe Platform::Administration::Application::Console do
  subject(:console) { described_class.new(repository:, root_authorization:) }

  let(:context) { Object.new }
  let(:repository) { instance_double(Platform::Administration::Application::Ports::AdministrationRepository) }
  let(:root_authorization) { instance_double(Platform::Administration::Application::Ports::RootAuthorization) }

  before do
    allow(repository).to receive(:call)
  end

  it "rejects an untrusted caller before invoking a repository" do
    allow(root_authorization).to receive(:trusted?).with(context).and_return(false)

    result = console.call(operation: :overview, context:)

    expect(result.error_code).to eq("authentication_required")
    expect(repository).not_to have_received(:call)
  end

  it "requires action-bound step-up before a sensitive command" do
    allow(root_authorization).to receive(:trusted?).with(context).and_return(true)
    allow(root_authorization).to receive(:step_up_satisfied?).with(
      context:,
      action_code: "platform.brand.status",
      target_id: "brand-id"
    ).and_return(false)

    result = console.call(
      operation: :transition_brand,
      context:,
      input: { id: "brand-id", status: "suspended" }
    )

    expect(result.error_code).to eq("step_up_required")
    expect(repository).not_to have_received(:call)
  end

  it "binds a governance countersign assurance to the exact proposal target" do
    allow(root_authorization).to receive(:trusted?).with(context).and_return(true)
    allow(root_authorization).to receive(:step_up_satisfied?).with(
      context:,
      action_code: "platform.owner.governance.countersign",
      target_id: "proposal-id"
    ).and_return(false)

    result = console.call(
      operation: :decide_owner_governance,
      context:,
      input: { id: "proposal-id", decision: "approve", reason: "Independent review" }
    )

    expect(result.error_code).to eq("step_up_required")
    expect(repository).not_to have_received(:call)
  end

  it "dispatches an authorized command through the single deep repository interface" do
    input = { id: "brand-id", status: "suspended" }
    allow(root_authorization).to receive(:trusted?).with(context).and_return(true)
    allow(root_authorization).to receive(:step_up_satisfied?).and_return(true)
    allow(repository).to receive(:call).with(
      operation: :transition_brand,
      context:,
      input: input.freeze
    ).and_return(brand: { id: "brand-id", status: "suspended" })

    result = console.call(operation: :transition_brand, context:, input:)

    expect(result).to be_success
    expect(result.data.dig(:brand, :status)).to eq("suspended")
  end
end
