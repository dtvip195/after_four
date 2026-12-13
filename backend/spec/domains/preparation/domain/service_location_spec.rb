require "rails_helper"

RSpec.describe Preparation::Domain::ValueObjects::ServiceLocation do
  it "normalizes an optional dine-in table reference" do
    location = described_class.new(channel: "dine_in", table_reference: "  Bàn   B07  ")

    expect(location).to have_attributes(channel: "dine_in", table_reference: "Bàn B07")
  end

  it "keeps takeaway valid without a table and rejects a retained table reference" do
    expect(described_class.new(channel: "takeaway")).to have_attributes(
      channel: "takeaway", table_reference: nil
    )
    expect { described_class.new(channel: "takeaway", table_reference: "B07") }
      .to raise_error(ArgumentError, "Only dine-in Preparation may retain a table reference")
  end

  it "rejects unknown channels and malformed references" do
    expect(described_class.valid?(channel: "delivery", table_reference: nil)).to be(false)
    expect(described_class.valid?(channel: "dine_in", table_reference: "#" * 33)).to be(false)
  end
end
