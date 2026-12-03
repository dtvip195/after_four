require "spec_helper"
require_relative "../../../../../app/contexts/platform/pagination/application/page_request"

RSpec.describe Platform::Pagination::Application::PageRequest do
  describe ".new" do
    it "provides conservative defaults" do
      request = described_class.new

      expect(request.page).to eq(1)
      expect(request.per_page).to eq(25)
      expect(request.offset).to eq(0)
    end

    it "normalizes decimal strings from an application boundary" do
      request = described_class.new(page: "3", per_page: "40")

      expect(request.page).to eq(3)
      expect(request.per_page).to eq(40)
      expect(request.offset).to eq(80)
    end

    it "is immutable" do
      request = described_class.new

      expect(request).to be_frozen
    end

    it "rejects invalid page values", :aggregate_failures do
      [ 0, -1, "", "1.5", "page", nil, 10_001 ].each do |value|
        expect { described_class.new(page: value) }
          .to raise_error(described_class::InvalidPage)
      end
    end

    it "rejects invalid page-size values", :aggregate_failures do
      [ 0, -1, "", "1.5", "many", nil, 101 ].each do |value|
        expect { described_class.new(per_page: value) }
          .to raise_error(described_class::InvalidPerPage)
      end
    end
  end
end
