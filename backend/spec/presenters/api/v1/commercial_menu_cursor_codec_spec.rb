require "rails_helper"

RSpec.describe Api::V1::CommercialMenuCursorCodec do
  subject(:codec) { described_class.new }

  let(:brand_id) { SecureRandom.uuid }
  let(:branch_id) { SecureRandom.uuid }
  let(:cursor) do
    Catalog::Application::Contracts::BranchCommercialMenuCursor.new(
      brand_id:,
      branch_id:,
      publication_revision: 2,
      publication_status: "published",
      menu_lock_version: 3,
      assortment_digest: "a" * 64,
      position: 50,
      assortment_id: SecureRandom.uuid
    )
  end

  it "round-trips the encrypted cursor within its Brand and Branch scope" do
    token = codec.encode(cursor:, brand_id:, branch_id:)

    expect(codec.decode(token:, brand_id:, branch_id:)).to have_attributes(
      brand_id:,
      branch_id:,
      publication_revision: 2,
      publication_status: "published",
      menu_lock_version: 3,
      assortment_digest: "a" * 64,
      position: 50,
      assortment_id: cursor.assortment_id
    )
  end

  it "rejects replay in another Branch" do
    token = codec.encode(cursor:, brand_id:, branch_id:)

    expect do
      codec.decode(token:, brand_id:, branch_id: SecureRandom.uuid)
    end.to raise_error(described_class::InvalidCursor)
  end
end
