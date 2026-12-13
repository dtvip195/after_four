require "rails_helper"

RSpec.describe Loyalty::Domain::Policies::PointsPolicy do
  describe ".earned_points" do
    it "earns one point for each complete VND 10,000 of eligible paid value" do
      expect(described_class.earned_points(9_999)).to eq(0)
      expect(described_class.earned_points(10_000)).to eq(1)
      expect(described_class.earned_points(125_999)).to eq(12)
    end

    it "excludes value paid with points" do
      expect(described_class.earned_points(120_000, redeemed_value: 20_000)).to eq(10)
    end
  end

  describe ".redemption_value" do
    it "requires at least ten whole points and caps redemption below the Order total" do
      expect(described_class.redemption_value(points: 10, order_total: 60_000)).to eq(10_000)
      expect(described_class.redemption_value(points: 60, order_total: 60_000)).to eq(59_000)
      expect { described_class.redemption_value(points: 9, order_total: 60_000) }
        .to raise_error(Loyalty::Domain::Errors::RuleViolation, /at least 10/)
    end
  end

  describe ".refunded_earned_points" do
    it "reverses cumulative earned points proportionally without over-reversing" do
      expect(described_class.refunded_earned_points(
        earned_points: 12, paid_amount: 125_000, cumulative_refunded_amount: 50_000
      )).to eq(4)
      expect(described_class.refunded_earned_points(
        earned_points: 12, paid_amount: 125_000, cumulative_refunded_amount: 125_000
      )).to eq(12)
    end
  end
end
