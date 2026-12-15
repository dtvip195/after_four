class AddBrandRuntimeBridgeScope < ActiveRecord::Migration[8.1]
  def up
    execute <<~SQL
      DO $block$
      BEGIN
        IF EXISTS (
          SELECT 1
          FROM brand_owner_memberships
          WHERE status IN ('active', 'suspended')
          GROUP BY owner_identity_id
          HAVING count(DISTINCT brand_id) > 1
        ) THEN
          RAISE EXCEPTION 'Owner migration blocked: an Owner has retained memberships in multiple Brands';
        END IF;

        IF EXISTS (
          SELECT 1 FROM users
          JOIN organizations ON organizations.id = users.organization_id
          WHERE users.brand_id <> organizations.brand_id
        ) THEN
          RAISE EXCEPTION 'Brand migration blocked: a workforce operational tenant belongs to another Brand';
        END IF;

        IF EXISTS (
          SELECT 1 FROM branches
          JOIN organizations ON organizations.id = branches.organization_id
          WHERE branches.brand_id <> organizations.brand_id
        ) THEN
          RAISE EXCEPTION 'Brand migration blocked: a Branch operational tenant belongs to another Brand';
        END IF;
      END
      $block$
    SQL
    add_index :organizations, :brand_id,
      unique: true,
      where: "platform_metadata->>'technical_scope' = 'brand_runtime_bridge'",
      name: "uq_organizations_brand_runtime_bridge"
  end

  def down
    remove_index :organizations, name: "uq_organizations_brand_runtime_bridge"
  end
end
