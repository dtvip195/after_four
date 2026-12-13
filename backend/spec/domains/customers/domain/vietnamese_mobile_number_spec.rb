require "rails_helper"

RSpec.describe Customers::Domain::ValueObjects::VietnameseMobileNumber do
  describe ".parse" do
    it "canonicalizes a valid domestic mobile number without guessing" do
      number = described_class.parse(" 098 765 4321 ")

      expect(number.to_s).to eq("0987654321")
      expect(number.last_four).to eq("4321")
    end

    it "accepts every currently selected official mobile allocation family" do
      %w[032 052 055 070 081 086 087 089 090 092 099].each do |prefix|
        expect(described_class.parse("#{prefix}1234567").to_s).to eq("#{prefix}1234567")
      end
    end

    it "rejects international, fixed-line, legacy and unknown inputs" do
      [ "+84987654321", "0241234567", "01681234567", "0541234567", "098765432" ].each do |value|
        expect { described_class.parse(value) }
          .to raise_error(Customers::Domain::Errors::RuleViolation, /Vietnamese mobile/)
      end
    end
  end
end
