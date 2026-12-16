require "rails_helper"

RSpec.describe AccessControl::Domain::PermissionCatalogue do
  let(:runtime_capabilities) do
    (
      Identity::Domain::ValueObjects::PosCapability.all +
      Identity::Domain::ValueObjects::BrandCapability.all
    ).map(&:value)
  end

  it "catalogues every runtime capability exactly once" do
    expect(described_class.identifiers).to contain_exactly(*runtime_capabilities)
    expect(described_class.identifiers).to eq(described_class.identifiers.uniq)
  end

  it "publishes complete display metadata without exposing inactive identifiers" do
    entries = described_class.grouped.values.flatten

    expect(entries.map { |entry| entry.fetch(:identifier) })
      .to contain_exactly(*runtime_capabilities)
    expect(entries).to all(include(:identifier, :domain, :label, :description))
    expect(entries).to all(satisfy do |entry|
      entry.values_at(:identifier, :domain, :label, :description).all?(&:present?)
    end)
    expect(described_class.capability?("workforce.staff.read")).to be(false)
    expect(described_class.capability?("reports.view")).to be(false)
    expect(described_class.capability?("reports.export")).to be(false)
  end
end
