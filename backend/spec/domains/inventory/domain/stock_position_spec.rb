require "rails_helper"

RSpec.describe Inventory::Domain::StockPosition do
  it "remains explicitly unvalued when a receipt has no verified cost" do
    position = described_class.uninitialized(material_id: SecureRandom.uuid, base_unit: "g")

    receipt = position.receive(quantity: "1000", unit_cost_vnd: nil)

    expect(position.initialized?).to be(true)
    expect(position.quantity.to_s("F")).to eq("1000.0")
    expect(position.average_unit_cost_vnd).to be_nil
    expect(receipt.total_cost_vnd).to be_nil
  end

  it "uses moving weighted average with exact decimal arithmetic" do
    position = described_class.uninitialized(material_id: SecureRandom.uuid, base_unit: "g")
    position.receive(quantity: "100", unit_cost_vnd: "2.5")
    position.receive(quantity: "300", unit_cost_vnd: "3.5")

    expect(position.average_unit_cost_vnd.to_s("F")).to eq("3.25")
    movement = position.consume(quantity: "40")
    expect(movement.total_cost_vnd.to_s("F")).to eq("130.0")
    expect(position.quantity.to_s("F")).to eq("360.0")
  end

  it "fails closed instead of creating negative stock" do
    position = described_class.uninitialized(material_id: SecureRandom.uuid, base_unit: "ml")
    position.receive(quantity: "100", unit_cost_vnd: "1")

    expect {
      position.consume(quantity: "100.001")
    }.to raise_error(Inventory::Domain::Errors::RuleViolation, /insufficient/)
  end

  it "applies a cutoff variance to the current balance without erasing later movements" do
    position = described_class.uninitialized(material_id: SecureRandom.uuid, base_unit: "g")
    position.receive(quantity: "1000", unit_cost_vnd: "60")
    position.receive(quantity: "500", unit_cost_vnd: "60")

    movement = position.adjust(quantity_delta: "-100")

    expect(movement.quantity.to_s("F")).to eq("-100.0")
    expect(position.quantity.to_s("F")).to eq("1400.0")
    expect(position.average_unit_cost_vnd.to_s("F")).to eq("60.0")
  end
end
