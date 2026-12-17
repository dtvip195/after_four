require "rails_helper"

RSpec.describe Orders::Domain::Policies::OrderVisibilityPolicy do
  subject(:policy) { described_class.new }

  it "limits the canonical Staff role to the current business day" do
    expect(policy.scope_for(authority_kind: :permission_profile, granted_capabilities: []))
      .to eq(:current_business_day)
  end

  it "gives an exact history capability Branch history visibility" do
    expect(policy.scope_for(
      authority_kind: :permission_profile,
      granted_capabilities: [ "pos.orders.history.read" ]
    ))
      .to eq(:all)
  end

  it "gives current Brand ownership Branch history visibility" do
    expect(policy.scope_for(authority_kind: :brand_ownership, granted_capabilities: []))
      .to eq(:all)
  end

  it "limits a compatibility profile without the exact capability to current-day visibility" do
    expect(policy.scope_for(authority_kind: :permission_profile, granted_capabilities: nil))
      .to eq(:current_business_day)
  end

  it "rejects untrusted authority evidence" do
    expect do
      policy.scope_for(authority_kind: :unknown, granted_capabilities: [ "pos.orders.history.read" ])
    end.to raise_error(ArgumentError, /authority/)
  end
end
