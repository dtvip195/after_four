require "rails_helper"

RSpec.describe Inventory::Domain::RecipeVersion do
  let(:now) { Time.utc(2026, 12, 13, 2, 0, 0) }
  let(:attributes) do
    {
      id: SecureRandom.uuid,
      organization_id: SecureRandom.uuid,
      branch_id: SecureRandom.uuid,
      catalog_variant_id: SecureRandom.uuid,
      version_number: 1,
      yield_quantity: "1",
      yield_unit: "each",
      servings_yield: "1",
      components: [
        { material_id: SecureRandom.uuid, quantity: "18", unit: "g" }
      ],
      evidence_reference: "OWNER-VERIFIED-RECIPE-001",
      created_by_actor_id: SecureRandom.uuid,
      created_at: now
    }
  end

  it "moves through explicit review and approval without changing components" do
    recipe = described_class.draft(**attributes)
    component = recipe.components.first

    recipe.submit(actor_id: SecureRandom.uuid, expected_version: 0, now: now + 60)
    recipe.approve(actor_id: SecureRandom.uuid, expected_version: 1, now: now + 120)
    recipe.activate(expected_version: 2, effective_at: now + 180, now: now + 180)

    expect(recipe.status).to eq("effective")
    expect(recipe.components.first).to eq(component)
    expect(recipe.approved_by_actor_id).not_to be_nil
    expect(recipe.effective_at).to eq(now + 180)
  end

  it "rejects a Recipe without attributable evidence" do
    expect {
      described_class.draft(**attributes.merge(evidence_reference: ""))
    }.to raise_error(Inventory::Domain::Errors::RuleViolation, /evidence/)
  end

  it "does not allow approval before submission" do
    recipe = described_class.draft(**attributes)

    expect {
      recipe.approve(actor_id: SecureRandom.uuid, expected_version: 0, now: now + 60)
    }.to raise_error(Inventory::Domain::Errors::RuleViolation, /submitted/)
  end
end
