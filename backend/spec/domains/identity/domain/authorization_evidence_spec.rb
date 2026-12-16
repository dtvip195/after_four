require "rails_helper"

RSpec.describe "Identity authorization evidence" do
  let(:link_class) { Identity::Domain::Entities::UserEmployeeLink }
  let(:effective_from) { Time.utc(2026, 11, 28, 1, 0, 0) }
  let(:effective_until) { Time.utc(2026, 11, 28, 2, 0, 0) }

  describe "UserEmployeeLink" do
    it "is immutable and applies the same half-open effective interval" do
      link = link_class.new(
        id: uuid(1),
        user_id: uuid(2),
        employee_id: uuid(3),
        brand_id: uuid(4),
        effective_from: effective_from,
        effective_until: effective_until
      )

      expect(link).to be_frozen
      expect(link.effective_at?(effective_from)).to be(true)
      expect(link.effective_at?(effective_until - 0.000001)).to be(true)
      expect(link.effective_at?(effective_until)).to be(false)
      expect(link.effective_at?(effective_from - 0.000001)).to be(false)
    end

    it "rejects malformed identifiers and invalid intervals without defining relink policy" do
      valid = {
        id: uuid(1), user_id: uuid(2), employee_id: uuid(3), brand_id: uuid(4),
        effective_from: effective_from, effective_until: effective_until
      }

      expect { link_class.new(**valid.merge(employee_id: "not-a-uuid")) }.to raise_error(ArgumentError)
      expect do
        link_class.new(**valid.merge(effective_until: effective_from))
      end.to raise_error(ArgumentError, "effective_until must be after effective_from")
      expect { link_class.new(**valid).effective_at?(nil) }.to raise_error(ArgumentError)
    end
  end

  def uuid(number)
    format("%08d-0000-0000-0000-%012d", number, number)
  end
end
