require "rails_helper"

RSpec.describe Identity::Application::UseCases::ManageOwnerBranchContext do
  let(:owner_id) { "11111111-1111-4111-8111-111111111111" }
  let(:session_id) { "22222222-2222-4222-8222-222222222222" }
  let(:brand_id) { "33333333-3333-4333-8333-333333333333" }
  let(:assignment_id) { "44444444-4444-4444-8444-444444444444" }
  let(:branch_id) { "55555555-5555-4555-8555-555555555555" }
  let(:other_branch_id) { "66666666-6666-4666-8666-666666666666" }
  let(:directory) { instance_double(Identity::Application::Ports::OwnerBranchContextDirectory) }
  let(:session_store) { instance_double(Identity::Application::Ports::OwnerSessionBranchContext) }
  let(:context) { trusted_context }
  let(:branches) do
    [
      { id: branch_id, name: "Hà Nội", timezone_name: "Asia/Ho_Chi_Minh" },
      { id: other_branch_id, name: "Đà Nẵng", timezone_name: "Asia/Ho_Chi_Minh" }
    ]
  end
  subject(:use_case) { described_class.new(directory:, session_store:) }

  before do
    allow(directory).to receive(:active_for).with(brand_id:).and_return(branches)
    allow(session_store).to receive(:select).and_return(true)
  end

  it "lists every active Branch in the Owner's Brand and preserves server selection" do
    snapshot = use_case.list(context: trusted_context(selected_branch_id: branch_id))

    expect(snapshot.selected_branch_id).to eq(branch_id)
    expect(snapshot.branches.map(&:id)).to eq([ branch_id, other_branch_id ])
    expect(snapshot.branches).to be_frozen
  end

  it "selects only an active Branch returned for the exact owned Brand" do
    snapshot = use_case.select(context:, branch_id: other_branch_id)

    expect(session_store).to have_received(:select).with(context:, branch_id: other_branch_id)
    expect(snapshot.selected_branch_id).to eq(other_branch_id)
  end

  it "rejects absent, malformed, and cross-Brand Branch references without changing the session" do
    expect(use_case.select(context:, branch_id: SecureRandom.uuid)).to be_nil
    expect(use_case.select(context:, branch_id: "not-a-uuid")).to be_nil
    expect(use_case.list(context: Object.new)).to be_nil
    expect(session_store).not_to have_received(:select)
  end

  it "fails closed if the session store cannot persist the selected Branch" do
    allow(session_store).to receive(:select).and_return(false)

    expect(use_case.select(context:, branch_id:)).to be_nil
  end

  def trusted_context(selected_branch_id: nil)
    Identity::Application::Contracts::TrustedOwnerContext.__send__(
      :issue,
      owner_identity_id: owner_id,
      session_id:,
      security_version: 1,
      brand_id:,
      owner_brand_assignment_id: assignment_id,
      selected_branch_id:
    )
  end
end
