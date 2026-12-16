require "rails_helper"

RSpec.describe AccessControl::Domain::Policies::EffectivePermissionPolicy do
  subject(:policy) { described_class.new }

  let(:assigned_branch) { SecureRandom.uuid }
  let(:other_assigned_branch) { SecureRandom.uuid }
  let(:unassigned_branch) { SecureRandom.uuid }
  let(:brand_branches) { [ assigned_branch, other_assigned_branch, unassigned_branch ] }

  def decide(capabilities:, report_grants: [], capability: "pos.orders.read", report: nil)
    policy.call(
      capability_codes: capabilities,
      report_grants:,
      capability_code: capability,
      report_request: report,
      current_branch_id: assigned_branch,
      assigned_branch_ids: [ assigned_branch, other_assigned_branch ],
      brand_branch_ids: brand_branches
    )
  end

  it "denies by default and never accepts a Manager title as authority" do
    decision = decide(capabilities: [])

    expect(decision).not_to be_allowed
    expect(decision.reason).to eq(:capability_not_granted)
  end

  it "allows an explicitly granted operational capability" do
    expect(decide(capabilities: [ "pos.orders.read" ])).to be_allowed
  end

  it "requires report category, period, and Branch scope to intersect" do
    grants = [
      { report_category: "sales", period_scope: "daily", branch_scope: "assigned_branches" }
    ]
    base = {
      report_category: "sales",
      period_scope: "daily",
      branch_id: other_assigned_branch
    }

    expect(decide(
      capabilities: [ "pos.reporting.daily_close.read" ],
      report_grants: grants,
      capability: "pos.reporting.daily_close.read",
      report: base
    )).to be_allowed
    expect(decide(
      capabilities: [ "pos.reporting.daily_close.read" ],
      report_grants: grants,
      capability: "pos.reporting.daily_close.read",
      report: base.merge(period_scope: "monthly")
    )).not_to be_allowed
    expect(decide(
      capabilities: [ "pos.reporting.daily_close.read" ],
      report_grants: grants,
      capability: "pos.reporting.daily_close.read",
      report: base.merge(report_category: "staff")
    )).not_to be_allowed
    expect(decide(
      capabilities: [ "pos.reporting.daily_close.read" ],
      report_grants: grants,
      capability: "pos.reporting.daily_close.read",
      report: base.merge(branch_id: unassigned_branch)
    )).not_to be_allowed
  end

  it "does not let all report categories bypass period or Branch scope" do
    grants = [
      { report_category: "all", period_scope: "daily", branch_scope: "current_branch" }
    ]

    expect(decide(
      capabilities: [ "pos.reporting.daily_close.read" ],
      report_grants: grants,
      capability: "pos.reporting.daily_close.read",
      report: { report_category: "staff", period_scope: "daily", branch_id: assigned_branch }
    )).to be_allowed
    expect(decide(
      capabilities: [ "pos.reporting.daily_close.read" ],
      report_grants: grants,
      capability: "pos.reporting.daily_close.read",
      report: { report_category: "staff", period_scope: "monthly", branch_id: assigned_branch }
    )).not_to be_allowed
    expect(decide(
      capabilities: [ "pos.reporting.daily_close.read" ],
      report_grants: grants,
      capability: "pos.reporting.daily_close.read",
      report: { report_category: "staff", period_scope: "daily", branch_id: other_assigned_branch }
    )).not_to be_allowed
  end

  it "grants all Brand Branches only through the separately selected data scope" do
    grants = [
      { report_category: "inventory_cost", period_scope: "custom",
        branch_scope: "all_brand_branches" }
    ]

    expect(decide(
      capabilities: [ "pos.inventory.cost.read" ],
      report_grants: grants,
      capability: "pos.inventory.cost.read",
      report: { report_category: "inventory_cost", period_scope: "custom",
                branch_id: unassigned_branch }
    )).to be_allowed
  end
end
