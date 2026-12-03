require "rails_helper"

RSpec.describe "Catalog commercial foundation" do
  describe Catalog::Domain::Entities::PriceVersion do
    let(:starts_at) { Time.utc(2026, 12, 10, 1) }
    let(:ends_at) { Time.utc(2026, 12, 11, 1) }

    def build_price(**overrides)
      described_class.new(
        id: SecureRandom.uuid,
        organization_id: SecureRandom.uuid,
        brand_id: SecureRandom.uuid,
        branch_id: SecureRandom.uuid,
        variant_id: SecureRandom.uuid,
        creation_request_id: SecureRandom.uuid,
        amount_minor: 33_000,
        currency_code: "VND",
        lifecycle_status: "published",
        effective_from: starts_at,
        effective_until: ends_at,
        published_at: starts_at - 1.hour,
        lock_version: 0,
        **overrides
      )
    end

    it "uses integer VND amounts and half-open effective intervals" do
      price = build_price

      expect(price).to be_effective_at(starts_at)
      expect(price).to be_effective_at(ends_at - 0.000001)
      expect(price).not_to be_effective_at(ends_at)
    end

    it "rejects zero, floating-point, invalid currency, and inverted intervals" do
      expect { build_price(amount_minor: 0) }.to raise_error(ArgumentError, /positive/)
      expect { build_price(amount_minor: 33_000.0) }.to raise_error(ArgumentError, /integer/)
      expect { build_price(currency_code: "USD") }.to raise_error(ArgumentError, /VND/)
      expect { build_price(effective_until: starts_at) }.to raise_error(ArgumentError, /after/)
    end

    it "does not treat a draft or cancelled price as effective" do
      expect(build_price(lifecycle_status: "draft", published_at: nil)).not_to be_effective_at(starts_at)
      expect(build_price(lifecycle_status: "cancelled", published_at: nil)).not_to be_effective_at(starts_at)
    end
  end

  describe Catalog::Domain::Services::ModifierSelectionValidator do
    subject(:validator) { described_class.new }

    let(:group_id) { SecureRandom.uuid }
    let(:other_group_id) { SecureRandom.uuid }
    let(:option_a) { SecureRandom.uuid }
    let(:option_b) { SecureRandom.uuid }
    let(:group) do
      Catalog::Domain::Entities::ModifierGroup.new(
        id: group_id,
        brand_id: SecureRandom.uuid,
        code: "SUGAR",
        name: "Sugar",
        minimum_selections: 1,
        maximum_selections: 2,
        lifecycle_status: "active",
        position: 0,
        option_ids: [ option_a, option_b ]
      )
    end

    it "accepts enabled options within the group cardinality" do
      result = validator.call(groups: [ group ], selections: { group_id => [ option_a ] })

      expect(result).to be_valid
      expect(result.reasons).to eq([])
    end

    it "rejects missing required choices, foreign options, and unknown groups" do
      missing = validator.call(groups: [ group ], selections: {})
      foreign = validator.call(groups: [ group ], selections: { group_id => [ SecureRandom.uuid ] })
      unknown = validator.call(groups: [ group ], selections: { other_group_id => [ option_a ] })

      expect(missing.reasons).to include(:modifier_minimum_not_met)
      expect(foreign.reasons).to include(:modifier_option_not_permitted)
      expect(unknown.reasons).to include(:modifier_group_not_permitted)
    end
  end

  describe Catalog::Domain::Services::SellabilityDecision do
    it "is sellable only when every mandatory commercial condition is satisfied" do
      decision = described_class.evaluate(
        category_active: true,
        product_active: true,
        variant_active: true,
        assigned_to_branch: true,
        branch_available: true,
        published_menu: true,
        effective_price: true,
        modifier_configuration_valid: true
      )

      expect(decision).to be_sellable
      expect(decision.reasons).to eq([])
    end

    it "returns stable structured reasons for every failed condition" do
      decision = described_class.evaluate(
        category_active: false,
        product_active: false,
        variant_active: false,
        assigned_to_branch: false,
        branch_available: false,
        published_menu: false,
        effective_price: false,
        modifier_configuration_valid: false
      )

      expect(decision).not_to be_sellable
      expect(decision.reasons).to eq(%i[
        category_inactive
        product_inactive
        variant_inactive
        not_assigned_to_branch
        branch_assortment_disabled
        menu_not_published
        no_effective_published_price
        invalid_modifier_configuration
      ])
    end
  end

  describe Catalog::Domain::Services::PriceLifecyclePolicy do
    it "owns update, submission, publication, and cancellation eligibility" do
      expect(described_class.evaluate(status: "draft", action: :update)).to be_allowed
      expect(described_class.evaluate(status: "draft", action: :submit)).to be_allowed
      expect(described_class.evaluate(status: "submitted", action: :publish)).to be_allowed
      expect(described_class.evaluate(status: "submitted", action: :cancel)).to be_allowed

      expect(described_class.evaluate(status: "submitted", action: :update)).not_to be_allowed
      expect(described_class.evaluate(status: "draft", action: :publish)).not_to be_allowed
      expect(described_class.evaluate(status: "published", action: :publish)).not_to be_allowed
      expect(described_class.evaluate(status: "cancelled", action: :publish)).not_to be_allowed
      expect(described_class.evaluate(status: "published", action: :cancel)).not_to be_allowed
      expect(described_class.evaluate(status: "cancelled", action: :submit)).not_to be_allowed
    end
  end

  describe Catalog::Domain::Services::BranchMenuCommercialCompleteness do
    def modifier_group(**overrides)
      described_class::ModifierGroupFacts.new(
        status: "active",
        minimum_selections: 1,
        maximum_selections: 2,
        active_options: 2,
        **overrides
      )
    end

    def entry(**overrides)
      described_class::EntryFacts.new(
        category_status: "active",
        product_status: "active",
        variant_status: "active",
        effective_published_price: true,
        modifier_groups: [ modifier_group ],
        **overrides
      )
    end

    it "accepts a non-empty menu only when every persisted commercial fact is complete" do
      complete = described_class.evaluate(entries: [ entry ])

      expect(complete).to be_complete
      expect(described_class.evaluate(entries: [])).not_to be_complete
    end

    it "returns stable reasons for lifecycle, price, and modifier incompleteness" do
      result = described_class.evaluate(entries: [ entry(
        category_status: "inactive",
        product_status: "draft",
        variant_status: "archived",
        effective_published_price: false,
        modifier_groups: [ modifier_group(
          status: "draft", minimum_selections: 2, maximum_selections: 3, active_options: 1
        ) ]
      ) ])

      expect(result).not_to be_complete
      expect(result.reasons).to contain_exactly(
        :category_inactive,
        :product_inactive,
        :variant_inactive,
        :no_effective_published_price,
        :modifier_group_inactive,
        :modifier_cardinality_unsatisfied
      )
    end
  end

  describe Catalog::Domain::Services::BranchMenuLifecyclePolicy do
    it "owns the Branch Menu invalidation caused by an Assortment change" do
      transition = described_class.after_assortment_change

      expect(transition).to have_attributes(status: :draft, published_at: nil)
    end
  end
end
