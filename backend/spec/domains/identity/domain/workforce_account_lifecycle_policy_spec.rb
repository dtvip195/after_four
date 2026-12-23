require_relative "../../../../app/contexts/identity/domain/policies/workforce_account_lifecycle_policy"

RSpec.describe Identity::Domain::Policies::WorkforceAccountLifecyclePolicy do
  subject(:policy) { described_class.new }

  it "allows Owner-controlled active, suspended, and deactivated transitions" do
    expect(policy.transition_allowed?(from: "active", to: "suspended")).to be(true)
    expect(policy.transition_allowed?(from: "suspended", to: "active")).to be(true)
    expect(policy.transition_allowed?(from: "active", to: "deactivated")).to be(true)
    expect(policy.transition_allowed?(from: "deactivated", to: "active")).to be(true)
  end

  it "does not reopen a deactivated account to a non-active state" do
    expect(policy.transition_allowed?(from: "deactivated", to: "suspended")).to be(false)
  end

  it "rejects statuses outside the workforce lifecycle" do
    expect { policy.transition_allowed?(from: "invited", to: "active") }
      .to raise_error(ArgumentError)
    expect { policy.transition_allowed?(from: "active", to: "invited") }
      .to raise_error(ArgumentError)
  end
end
