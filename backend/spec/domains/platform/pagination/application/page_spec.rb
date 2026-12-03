require "spec_helper"
require_relative "../../../../../app/contexts/platform/pagination/application/page"

RSpec.describe Platform::Pagination::Application::Page do
  it "exposes an immutable page with complete metadata" do
    page = described_class.new(
      items: [ "first", "second" ],
      page: 2,
      per_page: 2,
      total_count: 5,
      total_pages: 3
    )

    expect(page.items).to eq([ "first", "second" ])
    expect(page.page).to eq(2)
    expect(page.per_page).to eq(2)
    expect(page.total_count).to eq(5)
    expect(page.total_pages).to eq(3)
    expect(page).to be_frozen
    expect(page.items).to be_frozen
  end

  it "does not retain a caller-owned mutable items array" do
    items = [ "first" ]
    page = described_class.new(items:, page: 1, per_page: 25, total_count: 1, total_pages: 1)

    items << "second"

    expect(page.items).to eq([ "first" ])
  end

  it "rejects inconsistent metadata", :aggregate_failures do
    expect do
      described_class.new(items: [], page: 0, per_page: 25, total_count: 0, total_pages: 0)
    end.to raise_error(ArgumentError)
    expect do
      described_class.new(items: [], page: 1, per_page: 0, total_count: 0, total_pages: 0)
    end.to raise_error(ArgumentError)
    expect do
      described_class.new(items: [], page: 1, per_page: 25, total_count: -1, total_pages: 0)
    end.to raise_error(ArgumentError)
    expect do
      described_class.new(items: [], page: 1, per_page: 25, total_count: 1, total_pages: 0)
    end.to raise_error(ArgumentError)
    expect do
      described_class.new(items: [ "one", "two" ], page: 1, per_page: 25, total_count: 1, total_pages: 1)
    end.to raise_error(ArgumentError)
  end
end
