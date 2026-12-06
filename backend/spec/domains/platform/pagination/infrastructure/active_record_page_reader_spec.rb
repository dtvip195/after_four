require "rails_helper"

RSpec.describe Platform::Pagination::Infrastructure::ActiveRecordPageReader do
  let(:record_class) { Organization::Infrastructure::Persistence::OrganizationRecord }

  it "returns a bounded application page from an explicitly ordered relation" do
    records = [ "Alpha", "Bravo", "Charlie" ].map do |name|
      create(:organization_record, name: "Pagination #{name}")
    end
    relation = record_class.where(id: records.map(&:id)).order(:name)
    request = Platform::Pagination::Application::PageRequest.new(page: 2, per_page: 2)

    result = described_class.new.call(relation:, request:)

    expect(result).to be_a(Platform::Pagination::Application::Page)
    expect(result.items.map(&:name)).to eq([ "Pagination Charlie" ])
    expect(result.page).to eq(2)
    expect(result.per_page).to eq(2)
    expect(result.total_count).to eq(3)
    expect(result.total_pages).to eq(2)
  end

  it "rejects an unordered relation" do
    relation = record_class.where(id: SecureRandom.uuid)
    request = Platform::Pagination::Application::PageRequest.new

    expect { described_class.new.call(relation:, request:) }
      .to raise_error(described_class::UnorderedRelation)
  end

  it "requires the typed application request" do
    relation = record_class.order(:id)

    expect { described_class.new.call(relation:, request: { page: 1 }) }
      .to raise_error(ArgumentError, /request/)
  end
end
