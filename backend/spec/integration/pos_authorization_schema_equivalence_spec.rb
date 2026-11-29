require "rails_helper"
require Rails.root.join("spec/support/disposable_migration_database")

RSpec.describe "POS-2A B2 migrated/structure schema equivalence", :b2_database do
  it "compares exact semantic schemas on two fresh disposable targets" do
    skip("Package B database proof is not authorized") unless ENV["B2_DATABASE_PROOF_AUTHORIZED"] == "1"

    migrated_schema = nil
    structure_schema = nil
    DisposableMigrationDatabase.open do |migrated|
      migrated.migrate!
      migrated_schema = migrated.semantic_schema
    end
    DisposableMigrationDatabase.open do |structure_loaded|
      structure_loaded.load_structure!
      structure_schema = structure_loaded.semantic_schema
    end

    expect(structure_schema).to eq(migrated_schema)
  end
end
