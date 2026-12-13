require "rails_helper"

RSpec.describe Inventory::Domain::Measurement do
  it "normalizes exact same-dimension quantities without floating point" do
    measurement = described_class.new(quantity: "1.250", unit: "kg")

    expect(measurement.dimension).to eq("mass")
    expect(measurement.base_unit).to eq("g")
    expect(measurement.base_quantity.to_s("F")).to eq("1250.0")
  end

  it "rejects conversions across dimensions" do
    expect {
      described_class.convert(quantity: "1", from: "kg", to: "ml")
    }.to raise_error(Inventory::Domain::Errors::RuleViolation, /incompatible/)
  end

  it "requires a positive explicit factor for custom purchase units" do
    expect {
      described_class.normalize_purchase(quantity: "2", factor: nil, base_unit: "g")
    }.to raise_error(Inventory::Domain::Errors::RuleViolation, /factor/)
  end
end
