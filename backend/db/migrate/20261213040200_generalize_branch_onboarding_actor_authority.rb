class GeneralizeBranchOnboardingActorAuthority < ActiveRecord::Migration[8.1]
  def up
    add_column :branch_operational_profiles, :created_by_actor_type, :string, limit: 32
    add_column :branch_operational_profiles, :updated_by_actor_type, :string, limit: 32
    execute <<~SQL
      DO $block$
      BEGIN
        IF EXISTS (SELECT 1 FROM public.branch_operational_profiles) THEN
          RAISE EXCEPTION
            'Branch onboarding actor types require explicit historical classification';
        END IF;
      END;
      $block$;
    SQL
    change_column_null :branch_operational_profiles, :created_by_actor_type, false
    change_column_null :branch_operational_profiles, :updated_by_actor_type, false
    remove_foreign_key :branch_operational_profiles, column: :created_by_actor_id
    remove_foreign_key :branch_operational_profiles, column: :updated_by_actor_id
    add_check_constraint :branch_operational_profiles,
      "created_by_actor_type IN ('brand_owner', 'platform_root') " \
        "AND updated_by_actor_type IN ('brand_owner', 'platform_root')",
      name: "branch_operational_profiles_actor_authority"
  end

  def down
    raise ActiveRecord::IrreversibleMigration,
      "Owner/Root onboarding actor evidence cannot be safely collapsed into workforce User references"
  end
end
