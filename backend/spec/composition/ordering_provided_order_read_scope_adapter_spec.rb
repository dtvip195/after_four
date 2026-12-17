require "rails_helper"

RSpec.describe OrderingProvidedOrderReadScopeAdapter do
  let(:branch_id) { SecureRandom.uuid }
  let(:scope) { OrderingInternalOrderReadScopeAdapter.new.call(branch_id:) }

  it "returns the same trusted scope for its exact Branch" do
    adapter = described_class.new(read_scope: scope)

    expect(adapter.call(branch_id: branch_id.upcase)).to equal(scope)
  end

  it "rejects an untrusted scope" do
    expect { described_class.new(read_scope: Object.new) }
      .to raise_error(ArgumentError, "trusted Order read scope is required")
  end

  it "rejects a request for a different Branch" do
    adapter = described_class.new(read_scope: scope)

    expect { adapter.call(branch_id: SecureRandom.uuid) }
      .to raise_error(ArgumentError, "Order read scope Branch does not match")
  end
end
