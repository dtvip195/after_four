class ProvisionBrandDefaultRoles < ActiveRecord::Migration[8.1]
  STAFF_CAPABILITIES = %w[
    pos.catalog.menu.read pos.catalog.availability.read
    pos.orders.read pos.orders.create pos.orders.update pos.orders.confirm pos.orders.hold
    pos.orders.exceptions.read pos.orders.cancel
    pos.payments.read pos.payments.cash.confirm pos.payments.evidence.submit
    pos.cash.sessions.read pos.cash.sessions.open pos.cash.sessions.count
    pos.cash.sessions.handover pos.cash.movements.execute
    pos.preparation.dispatch.read pos.preparation.work.read pos.preparation.work.execute
    pos.preparation.handoff.read pos.preparation.handoff.execute
    pos.print_jobs.read pos.print_jobs.execute
    pos.preparation.remakes.read pos.preparation.remakes.request
    pos.preparation.remakes.execute
    pos.inventory.read pos.inventory.record
    pos.customers.read pos.customers.register pos.customers.associate
    pos.customers.service pos.loyalty.read pos.loyalty.redeem
  ].freeze

  MANAGER_DIRECT_CAPABILITIES = %w[
    pos.catalog.availability.manage
    pos.orders.history.read
    pos.orders.cancel.approve pos.orders.exceptions.close
    pos.payments.bank.observe pos.payments.review.read
    pos.payments.reconciliation.approve pos.payments.refund.request
    pos.payments.refund.approve pos.payments.refund.execute
    pos.cash.sessions.close pos.cash.sessions.force_close
    pos.cash.discrepancies.dispose pos.cash.movements.authorize
    pos.preparation.dispatch.recover pos.preparation.dispatch.retry
    pos.preparation.remakes.approve
    pos.reporting.daily_close.read pos.reporting.daily_close.prepare
    pos.reporting.daily_close.finalize
    pos.inventory.manage pos.inventory.approve pos.inventory.cost.read
    pos.customers.manage
    pos.loyalty.adjust.request pos.loyalty.adjust.approve
    catalog.read catalog.category.manage catalog.product.manage
    catalog.variant.manage catalog.modifier.manage catalog.price.manage
    catalog.branch_assortment.manage catalog.branch_menu.publish
  ].freeze

  def up
    add_role_identity
    add_revision_inheritance_and_provenance
    backfill_default_roles
  end

  def down
    if system_role_assignments_exist?
      raise ActiveRecord::IrreversibleMigration,
        "default roles are assigned; reconcile memberships before rollback"
    end

    %w[manager staff].each do |system_key|
      execute <<~SQL
        DELETE FROM public.permission_profile_revisions AS revisions
        USING public.permission_profiles AS profiles
        WHERE profiles.id = revisions.permission_profile_id
          AND profiles.system_key = #{connection.quote(system_key)};

        DELETE FROM public.permission_profiles
        WHERE system_key = #{connection.quote(system_key)};
      SQL
    end
    remove_foreign_key :permission_profile_revisions,
      name: :fk_permission_revisions_parent_brand
    remove_foreign_key :permission_profile_revisions,
      name: :fk_permission_revisions_platform_root_creator
    remove_check_constraint :permission_profile_revisions,
      name: :permission_profile_revisions_distinct_parent
    remove_check_constraint :permission_profile_revisions,
      name: :permission_profile_revisions_exactly_one_creator
    remove_column :permission_profile_revisions, :parent_permission_profile_revision_id
    remove_column :permission_profile_revisions, :created_by_platform_root_identity_id
    change_column_null :permission_profile_revisions, :created_by_owner_identity_id, false
    remove_index :permission_profiles, name: :uq_permission_profiles_brand_system_key
    remove_check_constraint :permission_profiles, name: :permission_profiles_system_key
    remove_column :permission_profiles, :system_key
  end

  private

  def add_role_identity
    add_column :permission_profiles, :system_key, :string, limit: 32
    add_check_constraint :permission_profiles,
      "system_key IS NULL OR system_key IN ('staff', 'manager')",
      name: :permission_profiles_system_key
    add_index :permission_profiles, %i[brand_id system_key],
      unique: true,
      where: "system_key IS NOT NULL",
      name: :uq_permission_profiles_brand_system_key
  end

  def add_revision_inheritance_and_provenance
    change_column_null :permission_profile_revisions, :created_by_owner_identity_id, true
    add_column :permission_profile_revisions,
      :created_by_platform_root_identity_id,
      :uuid
    add_column :permission_profile_revisions,
      :parent_permission_profile_revision_id,
      :uuid
    add_check_constraint :permission_profile_revisions,
      "num_nonnulls(created_by_owner_identity_id, created_by_platform_root_identity_id) = 1",
      name: :permission_profile_revisions_exactly_one_creator
    add_check_constraint :permission_profile_revisions,
      "parent_permission_profile_revision_id IS NULL OR " \
        "parent_permission_profile_revision_id <> id",
      name: :permission_profile_revisions_distinct_parent
    add_foreign_key :permission_profile_revisions, :platform_root_identities,
      column: :created_by_platform_root_identity_id,
      on_delete: :restrict,
      name: :fk_permission_revisions_platform_root_creator
    execute <<~SQL
      ALTER TABLE public.permission_profile_revisions
      ADD CONSTRAINT fk_permission_revisions_parent_brand
      FOREIGN KEY (parent_permission_profile_revision_id, brand_id)
      REFERENCES public.permission_profile_revisions(id, brand_id)
      ON DELETE RESTRICT;
    SQL
  end

  def backfill_default_roles
    ensure_backfill_is_unambiguous!
    execute <<~SQL
      WITH root AS (
        SELECT id FROM public.platform_root_identities WHERE status = 'active'
      ), role_templates(system_key, name, description) AS (
        VALUES
          ('staff', 'Nhân viên', 'Bán hàng và xử lý đơn tại các chi nhánh được phân công.'),
          ('manager', 'Quản lý', 'Quản lý vận hành, thực đơn và mọi quyền của Nhân viên.')
      )
      INSERT INTO public.permission_profiles (
        id, brand_id, system_key, name, description, status,
        lock_version, created_at, updated_at
      )
      SELECT
        md5(brands.id::text || ':default-role:' || templates.system_key)::uuid,
        brands.id, templates.system_key, templates.name, templates.description,
        'active', 0, statement_timestamp(), statement_timestamp()
      FROM public.brands AS brands
      CROSS JOIN role_templates AS templates
      CROSS JOIN root;

      WITH root AS (
        SELECT id FROM public.platform_root_identities WHERE status = 'active'
      )
      INSERT INTO public.permission_profile_revisions (
        id, permission_profile_id, brand_id, version, status,
        created_by_platform_root_identity_id,
        parent_permission_profile_revision_id,
        published_at, created_at, updated_at
      )
      SELECT
        md5(profiles.id::text || ':default-role-revision:1')::uuid,
        profiles.id, profiles.brand_id, 1, 'published', root.id,
        CASE profiles.system_key
          WHEN 'manager' THEN md5(staff.id::text || ':default-role-revision:1')::uuid
        END,
        statement_timestamp(), statement_timestamp(), statement_timestamp()
      FROM public.permission_profiles AS profiles
      CROSS JOIN root
      LEFT JOIN public.permission_profiles AS staff
        ON staff.brand_id = profiles.brand_id AND staff.system_key = 'staff'
      WHERE profiles.system_key IN ('staff', 'manager');
    SQL
    insert_capabilities("staff", STAFF_CAPABILITIES)
    insert_capabilities("manager", MANAGER_DIRECT_CAPABILITIES)
    execute <<~SQL
      INSERT INTO public.report_permission_grants (
        id, permission_profile_revision_id, report_category,
        period_scope, branch_scope, created_at, updated_at
      )
      SELECT gen_random_uuid(), revisions.id, grants.report_category,
             grants.period_scope, 'current_branch',
             statement_timestamp(), statement_timestamp()
      FROM public.permission_profile_revisions AS revisions
      JOIN public.permission_profiles AS profiles
        ON profiles.id = revisions.permission_profile_id
      CROSS JOIN (VALUES ('all', 'daily'), ('inventory_cost', 'custom'))
        AS grants(report_category, period_scope)
      WHERE profiles.system_key = 'manager' AND revisions.version = 1;
    SQL
  end

  def ensure_backfill_is_unambiguous!
    root_count = select_value(<<~SQL).to_i
      SELECT count(*) FROM public.platform_root_identities WHERE status = 'active'
    SQL
    brand_count = select_value("SELECT count(*) FROM public.brands").to_i
    if brand_count.positive? && root_count != 1
      raise ActiveRecord::MigrationError,
        "default-role backfill requires exactly one active Platform Root"
    end

    conflict_count = select_value(<<~SQL).to_i
      SELECT count(*)
      FROM public.permission_profiles
      WHERE status <> 'archived'
        AND lower(name) IN (lower('Nhân viên'), lower('Quản lý'))
    SQL
    return if conflict_count.zero?

    raise ActiveRecord::MigrationError,
      "default-role names conflict with existing active permission profiles"
  end

  def insert_capabilities(system_key, capabilities)
    values = capabilities.map { |capability| connection.quote(capability) }.join(", ")
    execute <<~SQL
      INSERT INTO public.permission_grants (
        id, permission_profile_revision_id, capability_code, created_at, updated_at
      )
      SELECT gen_random_uuid(), revisions.id, capabilities.capability_code,
             statement_timestamp(), statement_timestamp()
      FROM public.permission_profile_revisions AS revisions
      JOIN public.permission_profiles AS profiles
        ON profiles.id = revisions.permission_profile_id
      CROSS JOIN unnest(ARRAY[#{values}]::varchar[]) AS capabilities(capability_code)
      WHERE profiles.system_key = #{connection.quote(system_key)}
        AND revisions.version = 1;
    SQL
  end

  def system_role_assignments_exist?
    select_value(<<~SQL).to_i.positive?
      SELECT count(*)
      FROM public.workforce_branch_memberships AS memberships
      JOIN public.permission_profile_revisions AS revisions
        ON revisions.id = memberships.permission_profile_revision_id
      JOIN public.permission_profiles AS profiles
        ON profiles.id = revisions.permission_profile_id
      WHERE profiles.system_key IN ('staff', 'manager')
    SQL
  end
end
