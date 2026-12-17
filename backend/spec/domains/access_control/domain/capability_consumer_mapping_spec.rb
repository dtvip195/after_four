require "rails_helper"

RSpec.describe "canonical capability consumer mapping" do
  let(:catalogue) { AccessControl::Domain::PermissionCatalogue }
  let(:pos_values) { Identity::Domain::ValueObjects::PosCapability.all.map(&:value) }
  let(:brand_values) { Identity::Domain::ValueObjects::BrandCapability.all.map(&:value) }

  it "maps every active AccessControl capability to exactly one generated Identity value" do
    expect(pos_values).to eq(catalogue::POS_IDENTIFIERS)
    expect(brand_values).to eq(catalogue::BRAND_IDENTIFIERS)
    expect(pos_values + brand_values).to contain_exactly(*catalogue.identifiers)
    expect(pos_values & brand_values).to be_empty
  end

  it "rejects unknown and deprecated capability strings explicitly" do
    expect(catalogue::DEPRECATED_IDENTIFIERS).to eq({})
    expect(catalogue.capability?("pos.unknown.execute")).to be(false)
    expect(Identity::Domain::ValueObjects::PosCapability.resolve("pos.unknown.execute")).to be_nil
    expect(Identity::Domain::ValueObjects::BrandCapability.resolve("catalog.unknown.manage")).to be_nil
  end

  it "keeps the generated compatibility value objects byte-for-byte current" do
    command = [ Rails.root.join("script/generate_identity_capabilities").to_s, "--check" ]
    expect(system(*command)).to be(true)
  end
end
