class CreateCatalogCommercialFoundation < ActiveRecord::Migration[8.1]
  LIFECYCLE = "lifecycle_status IN ('draft', 'active', 'inactive', 'archived')"
  PRICE_LIFECYCLE = "lifecycle_status IN ('draft', 'submitted', 'published', 'cancelled')"

  def up
    add_catalog_composite_keys!
    create_modifier_groups!
    create_modifier_options!
    create_modifier_applications!
    create_branch_assortments!
    create_price_versions!
    create_branch_menus!
    create_retention_and_price_functions!
    create_retention_and_price_triggers!
  end

  def down
    ensure_commercial_tables_empty!
    drop_commercial_triggers_and_functions!
    drop_table :catalog_branch_menus
    drop_table :catalog_price_versions
    drop_table :catalog_branch_assortments
    drop_table :catalog_modifier_applications
    drop_table :catalog_modifier_options
    drop_table :catalog_modifier_groups
    remove_index :product_variants, name: "uq_product_variants_id_product_brand"
    remove_index :product_variants, name: "uq_product_variants_id_brand"
  end

  private

  def add_catalog_composite_keys!
    add_index :product_variants, [ :id, :brand_id ], unique: true,
      name: "uq_product_variants_id_brand"
    add_index :product_variants, [ :id, :product_id, :brand_id ], unique: true,
      name: "uq_product_variants_id_product_brand"
  end

  def create_modifier_groups!
    create_table :catalog_modifier_groups, id: :uuid do |table|
      table.uuid :brand_id, null: false
      table.string :code, null: false, limit: 64
      table.string :name, null: false, limit: 150
      table.integer :minimum_selections, null: false, default: 0
      table.integer :maximum_selections, null: false
      table.integer :position, null: false, default: 0
      table.string :lifecycle_status, null: false, limit: 16, default: "draft"
      table.integer :lock_version, null: false, default: 0
      table.timestamps
    end

    add_check_constraint :catalog_modifier_groups, "code ~ '^[A-Z0-9_-]+$'",
      name: "catalog_modifier_groups_code_canonical"
    add_check_constraint :catalog_modifier_groups,
      "length(btrim(name)) > 0", name: "catalog_modifier_groups_name_nonblank"
    add_check_constraint :catalog_modifier_groups,
      "minimum_selections >= 0 AND maximum_selections > 0 AND maximum_selections >= minimum_selections",
      name: "catalog_modifier_groups_cardinality_valid"
    add_check_constraint :catalog_modifier_groups, "position >= 0",
      name: "catalog_modifier_groups_position_nonnegative"
    add_check_constraint :catalog_modifier_groups, LIFECYCLE,
      name: "catalog_modifier_groups_lifecycle_allowed"
    add_check_constraint :catalog_modifier_groups, "lock_version >= 0",
      name: "catalog_modifier_groups_lock_version_nonnegative"
    add_index :catalog_modifier_groups, [ :brand_id, :code ], unique: true,
      name: "uq_catalog_modifier_groups_brand_code"
    add_index :catalog_modifier_groups, [ :id, :brand_id ], unique: true,
      name: "uq_catalog_modifier_groups_id_brand"
    add_foreign_key :catalog_modifier_groups, :brands, column: :brand_id,
      name: "fk_catalog_modifier_groups_brand", on_delete: :restrict
  end

  def create_modifier_options!
    create_table :catalog_modifier_options, id: :uuid do |table|
      table.uuid :brand_id, null: false
      table.uuid :modifier_group_id, null: false
      table.string :code, null: false, limit: 64
      table.string :name, null: false, limit: 150
      table.integer :position, null: false, default: 0
      table.string :lifecycle_status, null: false, limit: 16, default: "draft"
      table.integer :lock_version, null: false, default: 0
      table.timestamps
    end

    add_check_constraint :catalog_modifier_options, "code ~ '^[A-Z0-9_-]+$'",
      name: "catalog_modifier_options_code_canonical"
    add_check_constraint :catalog_modifier_options,
      "length(btrim(name)) > 0", name: "catalog_modifier_options_name_nonblank"
    add_check_constraint :catalog_modifier_options, "position >= 0",
      name: "catalog_modifier_options_position_nonnegative"
    add_check_constraint :catalog_modifier_options, LIFECYCLE,
      name: "catalog_modifier_options_lifecycle_allowed"
    add_check_constraint :catalog_modifier_options, "lock_version >= 0",
      name: "catalog_modifier_options_lock_version_nonnegative"
    add_index :catalog_modifier_options, [ :brand_id, :code ], unique: true,
      name: "uq_catalog_modifier_options_brand_code"
    add_index :catalog_modifier_options, [ :modifier_group_id, :lifecycle_status, :position, :id ],
      name: "idx_catalog_modifier_options_group_status_position"
    add_foreign_key :catalog_modifier_options, :catalog_modifier_groups,
      column: [ :modifier_group_id, :brand_id ], primary_key: [ :id, :brand_id ],
      name: "fk_catalog_modifier_options_group_brand", on_delete: :restrict
  end

  def create_modifier_applications!
    create_table :catalog_modifier_applications, id: :uuid do |table|
      table.uuid :brand_id, null: false
      table.uuid :modifier_group_id, null: false
      table.uuid :product_id, null: false
      table.uuid :variant_id
      table.boolean :enabled, null: false, default: false
      table.integer :position, null: false, default: 0
      table.integer :lock_version, null: false, default: 0
      table.timestamps
    end

    add_check_constraint :catalog_modifier_applications, "position >= 0",
      name: "catalog_modifier_applications_position_nonnegative"
    add_check_constraint :catalog_modifier_applications, "lock_version >= 0",
      name: "catalog_modifier_applications_lock_version_nonnegative"
    add_index :catalog_modifier_applications,
      [ :modifier_group_id, :product_id, :variant_id ], unique: true,
      name: "uq_catalog_modifier_applications_scope", nulls_not_distinct: true
    add_foreign_key :catalog_modifier_applications, :catalog_modifier_groups,
      column: [ :modifier_group_id, :brand_id ], primary_key: [ :id, :brand_id ],
      name: "fk_catalog_modifier_applications_group_brand", on_delete: :restrict
    add_foreign_key :catalog_modifier_applications, :products,
      column: [ :product_id, :brand_id ], primary_key: [ :id, :brand_id ],
      name: "fk_catalog_modifier_applications_product_brand", on_delete: :restrict
    add_foreign_key :catalog_modifier_applications, :product_variants,
      column: [ :variant_id, :product_id, :brand_id ], primary_key: [ :id, :product_id, :brand_id ],
      name: "fk_catalog_modifier_applications_variant_product_brand", on_delete: :restrict
  end

  def create_branch_assortments!
    create_table :catalog_branch_assortments, id: :uuid do |table|
      table.uuid :organization_id, null: false
      table.uuid :brand_id, null: false
      table.uuid :branch_id, null: false
      table.uuid :variant_id, null: false
      table.boolean :included, null: false, default: false
      table.boolean :available, null: false, default: false
      table.integer :position, null: false, default: 0
      table.integer :lock_version, null: false, default: 0
      table.timestamps
    end

    add_check_constraint :catalog_branch_assortments, "position >= 0",
      name: "catalog_branch_assortments_position_nonnegative"
    add_check_constraint :catalog_branch_assortments, "lock_version >= 0",
      name: "catalog_branch_assortments_lock_version_nonnegative"
    add_index :catalog_branch_assortments, [ :branch_id, :variant_id ], unique: true,
      name: "uq_catalog_branch_assortments_branch_variant"
    add_index :catalog_branch_assortments, [ :branch_id, :included, :available, :position, :id ],
      name: "idx_catalog_branch_assortments_effective"
    add_foreign_key :catalog_branch_assortments, :brands,
      column: [ :brand_id, :organization_id ], primary_key: [ :id, :organization_id ],
      name: "fk_catalog_branch_assortments_brand_organization", on_delete: :restrict
    add_foreign_key :catalog_branch_assortments, :branches,
      column: [ :branch_id, :brand_id ], primary_key: [ :id, :brand_id ],
      name: "fk_catalog_branch_assortments_branch_brand", on_delete: :restrict
    add_foreign_key :catalog_branch_assortments, :product_variants,
      column: [ :variant_id, :brand_id ], primary_key: [ :id, :brand_id ],
      name: "fk_catalog_branch_assortments_variant_brand", on_delete: :restrict
  end

  def create_price_versions!
    create_table :catalog_price_versions, id: :uuid do |table|
      table.uuid :organization_id, null: false
      table.uuid :brand_id, null: false
      table.uuid :branch_id, null: false
      table.uuid :variant_id, null: false
      table.uuid :creation_request_id, null: false
      table.bigint :amount_minor, null: false
      table.string :currency_code, null: false, limit: 3, default: "VND"
      table.string :lifecycle_status, null: false, limit: 16, default: "draft"
      table.datetime :effective_from, null: false
      table.datetime :effective_until
      table.datetime :submitted_at
      table.datetime :published_at
      table.datetime :cancelled_at
      table.uuid :publication_decision_reference
      table.integer :lock_version, null: false, default: 0
      table.timestamps
    end

    add_check_constraint :catalog_price_versions, "amount_minor > 0",
      name: "catalog_price_versions_amount_positive"
    add_check_constraint :catalog_price_versions, "currency_code = 'VND'",
      name: "catalog_price_versions_currency_vnd"
    add_check_constraint :catalog_price_versions, PRICE_LIFECYCLE,
      name: "catalog_price_versions_lifecycle_allowed"
    add_check_constraint :catalog_price_versions,
      "effective_until IS NULL OR effective_until > effective_from",
      name: "catalog_price_versions_interval_valid"
    add_check_constraint :catalog_price_versions,
      <<~SQL.squish,
        (lifecycle_status = 'draft' AND submitted_at IS NULL AND published_at IS NULL AND cancelled_at IS NULL)
        OR (lifecycle_status = 'submitted' AND submitted_at IS NOT NULL AND published_at IS NULL AND cancelled_at IS NULL)
        OR (lifecycle_status = 'published' AND submitted_at IS NOT NULL AND published_at IS NOT NULL AND cancelled_at IS NULL AND publication_decision_reference IS NOT NULL)
        OR (lifecycle_status = 'cancelled' AND cancelled_at IS NOT NULL)
      SQL
      name: "catalog_price_versions_state_evidence_valid"
    add_check_constraint :catalog_price_versions, "lock_version >= 0",
      name: "catalog_price_versions_lock_version_nonnegative"
    add_index :catalog_price_versions, [ :variant_id, :branch_id, :effective_from, :id ],
      name: "idx_catalog_price_versions_resolution"
    add_index :catalog_price_versions, [ :organization_id, :creation_request_id ], unique: true,
      name: "uq_catalog_price_versions_creation_request"
    add_foreign_key :catalog_price_versions, :brands,
      column: [ :brand_id, :organization_id ], primary_key: [ :id, :organization_id ],
      name: "fk_catalog_price_versions_brand_organization", on_delete: :restrict
    add_foreign_key :catalog_price_versions, :branches,
      column: [ :branch_id, :brand_id ], primary_key: [ :id, :brand_id ],
      name: "fk_catalog_price_versions_branch_brand", on_delete: :restrict
    add_foreign_key :catalog_price_versions, :product_variants,
      column: [ :variant_id, :brand_id ], primary_key: [ :id, :brand_id ],
      name: "fk_catalog_price_versions_variant_brand", on_delete: :restrict
    execute <<~SQL
      ALTER TABLE public.catalog_price_versions
      ADD CONSTRAINT catalog_price_versions_no_published_overlap
      EXCLUDE USING gist (
        branch_id WITH =,
        variant_id WITH =,
        tstzrange(effective_from, effective_until, '[)') WITH &&
      ) WHERE (lifecycle_status = 'published')
      DEFERRABLE INITIALLY IMMEDIATE;
    SQL
  end

  def create_branch_menus!
    create_table :catalog_branch_menus, id: :uuid do |table|
      table.uuid :organization_id, null: false
      table.uuid :brand_id, null: false
      table.uuid :branch_id, null: false
      table.string :publication_status, null: false, limit: 16, default: "draft"
      table.datetime :published_at
      table.integer :publication_revision, null: false, default: 0
      table.integer :lock_version, null: false, default: 0
      table.timestamps
    end

    add_check_constraint :catalog_branch_menus,
      "publication_status IN ('draft', 'published')",
      name: "catalog_branch_menus_status_allowed"
    add_check_constraint :catalog_branch_menus,
      "(publication_status = 'draft' AND published_at IS NULL) OR (publication_status = 'published' AND published_at IS NOT NULL)",
      name: "catalog_branch_menus_publication_evidence_valid"
    add_check_constraint :catalog_branch_menus,
      "publication_revision >= 0 AND lock_version >= 0",
      name: "catalog_branch_menus_versions_nonnegative"
    add_index :catalog_branch_menus, :branch_id, unique: true,
      name: "uq_catalog_branch_menus_branch"
    add_foreign_key :catalog_branch_menus, :brands,
      column: [ :brand_id, :organization_id ], primary_key: [ :id, :organization_id ],
      name: "fk_catalog_branch_menus_brand_organization", on_delete: :restrict
    add_foreign_key :catalog_branch_menus, :branches,
      column: [ :branch_id, :brand_id ], primary_key: [ :id, :brand_id ],
      name: "fk_catalog_branch_menus_branch_brand", on_delete: :restrict
  end

  def create_retention_and_price_functions!
    execute <<~SQL
      CREATE FUNCTION public.catalog_reject_commercial_purge()
      RETURNS trigger LANGUAGE plpgsql VOLATILE
      SET search_path = pg_catalog, public
      AS $function$
      BEGIN
        RAISE EXCEPTION 'Catalog commercial history cannot be deleted'
          USING ERRCODE = '23514', CONSTRAINT = TG_TABLE_NAME || '_purge_forbidden';
      END;
      $function$;

      CREATE FUNCTION public.catalog_protect_price_version_history()
      RETURNS trigger LANGUAGE plpgsql VOLATILE
      SET search_path = pg_catalog, public
      AS $function$
      BEGIN
        IF NEW.organization_id IS DISTINCT FROM OLD.organization_id
          OR NEW.brand_id IS DISTINCT FROM OLD.brand_id
          OR NEW.branch_id IS DISTINCT FROM OLD.branch_id
          OR NEW.variant_id IS DISTINCT FROM OLD.variant_id
          OR NEW.creation_request_id IS DISTINCT FROM OLD.creation_request_id THEN
          RAISE EXCEPTION 'Price scope is immutable'
            USING ERRCODE = '23514', CONSTRAINT = 'catalog_price_versions_scope_immutable';
        END IF;

        IF OLD.lifecycle_status IN ('published', 'cancelled') AND (
          NEW.amount_minor IS DISTINCT FROM OLD.amount_minor
          OR NEW.currency_code IS DISTINCT FROM OLD.currency_code
          OR NEW.effective_from IS DISTINCT FROM OLD.effective_from
          OR NEW.effective_until IS DISTINCT FROM OLD.effective_until
          OR NEW.submitted_at IS DISTINCT FROM OLD.submitted_at
          OR NEW.published_at IS DISTINCT FROM OLD.published_at
          OR NEW.publication_decision_reference IS DISTINCT FROM OLD.publication_decision_reference
        ) THEN
          RAISE EXCEPTION 'Published Price history is immutable'
            USING ERRCODE = '23514', CONSTRAINT = 'catalog_price_versions_history_immutable';
        END IF;

        IF OLD.lifecycle_status = 'published' AND NEW.lifecycle_status NOT IN ('published', 'cancelled') THEN
          RAISE EXCEPTION 'Published Price can only remain published or be cancelled'
            USING ERRCODE = '23514', CONSTRAINT = 'catalog_price_versions_transition_allowed';
        ELSIF OLD.lifecycle_status = 'cancelled' AND NEW.lifecycle_status <> 'cancelled' THEN
          RAISE EXCEPTION 'Cancelled Price is terminal'
            USING ERRCODE = '23514', CONSTRAINT = 'catalog_price_versions_transition_allowed';
        ELSIF OLD.lifecycle_status = 'draft' AND NEW.lifecycle_status NOT IN ('draft', 'submitted', 'cancelled') THEN
          RAISE EXCEPTION 'Draft Price transition is invalid'
            USING ERRCODE = '23514', CONSTRAINT = 'catalog_price_versions_transition_allowed';
        ELSIF OLD.lifecycle_status = 'submitted' AND NEW.lifecycle_status NOT IN ('submitted', 'draft', 'published', 'cancelled') THEN
          RAISE EXCEPTION 'Submitted Price transition is invalid'
            USING ERRCODE = '23514', CONSTRAINT = 'catalog_price_versions_transition_allowed';
        END IF;
        RETURN NEW;
      END;
      $function$;
    SQL
  end

  def create_retention_and_price_triggers!
    %i[
      catalog_modifier_groups catalog_modifier_options catalog_modifier_applications
      catalog_branch_assortments catalog_price_versions catalog_branch_menus
    ].each do |table|
      execute <<~SQL
        CREATE TRIGGER #{table}_purge_forbidden
        BEFORE DELETE ON public.#{table}
        FOR EACH ROW EXECUTE FUNCTION public.catalog_reject_commercial_purge();
      SQL
    end
    execute <<~SQL
      CREATE TRIGGER catalog_price_versions_history_protected
      BEFORE UPDATE ON public.catalog_price_versions
      FOR EACH ROW EXECUTE FUNCTION public.catalog_protect_price_version_history();
    SQL
  end

  def ensure_commercial_tables_empty!
    %i[
      catalog_branch_menus catalog_price_versions catalog_branch_assortments
      catalog_modifier_applications catalog_modifier_options catalog_modifier_groups
    ].each do |table|
      next unless table_exists?(table)
      next if select_value("SELECT COUNT(*) FROM #{quote_table_name(table)}").to_i.zero?

      raise ActiveRecord::MigrationError, "Rollback refused because #{table} contains retained history"
    end
  end

  def drop_commercial_triggers_and_functions!
    execute <<~SQL
      DROP TRIGGER IF EXISTS catalog_price_versions_history_protected ON public.catalog_price_versions;
      DROP TRIGGER IF EXISTS catalog_branch_menus_purge_forbidden ON public.catalog_branch_menus;
      DROP TRIGGER IF EXISTS catalog_price_versions_purge_forbidden ON public.catalog_price_versions;
      DROP TRIGGER IF EXISTS catalog_branch_assortments_purge_forbidden ON public.catalog_branch_assortments;
      DROP TRIGGER IF EXISTS catalog_modifier_applications_purge_forbidden ON public.catalog_modifier_applications;
      DROP TRIGGER IF EXISTS catalog_modifier_options_purge_forbidden ON public.catalog_modifier_options;
      DROP TRIGGER IF EXISTS catalog_modifier_groups_purge_forbidden ON public.catalog_modifier_groups;
      DROP FUNCTION IF EXISTS public.catalog_protect_price_version_history();
      DROP FUNCTION IF EXISTS public.catalog_reject_commercial_purge();
    SQL
  end
end
