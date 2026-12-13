require "rails_helper"

RSpec.describe Orders::Domain::ValueObjects::TableReference do
  it "normalizes an optional bounded dine-in reference" do
    expect(described_class.new("  Bàn   12 ").to_s).to eq("Bàn 12")
    expect(described_class.optional(nil)).to be_nil
    expect(described_class.optional("   ")).to be_nil
  end

  it "rejects oversized or control-character references" do
    expect { described_class.new("x" * 33) }.to raise_error(ArgumentError)
    expect { described_class.new("Bàn\n12") }.to raise_error(ArgumentError)
  end
end
