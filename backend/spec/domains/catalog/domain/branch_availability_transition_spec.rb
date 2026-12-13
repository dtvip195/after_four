require "rails_helper"

RSpec.describe Catalog::Domain::Services::BranchAvailabilityTransition do
  subject(:policy) { described_class.new }

  it "requires a reason only when marking a product unavailable" do
    expect(policy.evaluate(current_available: true, requested_available: false, reason: "Hết nguyên liệu"))
      .to eq(reason: "Hết nguyên liệu")
    expect { policy.evaluate(current_available: true, requested_available: false, reason: " ") }
      .to raise_error(ArgumentError, /reason/i)
    expect(policy.evaluate(current_available: false, requested_available: true, reason: nil))
      .to eq(reason: nil)
  end

  it "rejects a no-op transition" do
    expect { policy.evaluate(current_available: true, requested_available: true, reason: nil) }
      .to raise_error(ArgumentError, /already/i)
  end
end
