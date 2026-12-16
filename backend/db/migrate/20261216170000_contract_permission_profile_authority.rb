class ContractPermissionProfileAuthority < ActiveRecord::Migration[8.1]
  LEGACY_TABLES = %w[
    role_assignments
    session_mfa_assurances
    business_action_assurances
    business_authentication_events
    business_webauthn_accounts
    business_webauthn_ceremonies
    business_webauthn_credentials
  ].freeze

  AUTHORITY_SIGNATURE = <<~SQL.squish.freeze
    character varying, uuid, uuid, uuid, uuid, uuid, character varying,
    character varying, uuid, uuid, uuid, timestamp with time zone
  SQL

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

  MANAGER_CAPABILITIES = %w[
    pos.catalog.menu.read pos.catalog.availability.read pos.catalog.availability.manage
    pos.orders.read pos.orders.create pos.orders.update pos.orders.confirm pos.orders.hold
    pos.orders.exceptions.read pos.orders.cancel pos.orders.cancel.approve
    pos.orders.exceptions.close
    pos.payments.read pos.payments.cash.confirm pos.payments.evidence.submit
    pos.payments.bank.observe pos.payments.review.read
    pos.payments.reconciliation.approve pos.payments.refund.request
    pos.payments.refund.approve pos.payments.refund.execute
    pos.cash.sessions.read pos.cash.sessions.open pos.cash.sessions.count
    pos.cash.sessions.handover pos.cash.sessions.close pos.cash.sessions.force_close
    pos.cash.discrepancies.dispose pos.cash.movements.authorize pos.cash.movements.execute
    pos.preparation.dispatch.read pos.preparation.dispatch.recover
    pos.preparation.dispatch.retry pos.preparation.work.read pos.preparation.work.execute
    pos.preparation.handoff.read pos.preparation.handoff.execute
    pos.print_jobs.read pos.print_jobs.execute
    pos.preparation.remakes.read pos.preparation.remakes.request
    pos.preparation.remakes.approve pos.preparation.remakes.execute
    pos.reporting.daily_close.read pos.reporting.daily_close.prepare
    pos.reporting.daily_close.finalize
    pos.inventory.read pos.inventory.record pos.inventory.manage pos.inventory.approve
    pos.inventory.cost.read
    pos.customers.read pos.customers.register pos.customers.associate
    pos.customers.service pos.customers.manage
    pos.loyalty.read pos.loyalty.redeem pos.loyalty.adjust.request
    pos.loyalty.adjust.approve
  ].freeze

  def up
    create_migration_exception_registry
    create_legacy_permission_profiles
    migrate_current_role_assignments
    record_role_assignment_exceptions
    contract_workforce_invitations
    migrate_workforce_invitations
    migrate_invitation_delegations
    contract_owner_assignment_references
    replace_session_revocation_functions
    replace_operational_authority_functions
    contract_operational_authority_constraints
    remove_business_authentication_functions
    archive_legacy_authority_tables
  end

  def down
    raise ActiveRecord::IrreversibleMigration,
      "Permission Profiles are the sole workforce authority"
  end

  private

  def create_migration_exception_registry
    create_table :workforce_authority_migration_exceptions, id: :uuid do |table|
      table.string :source_type, null: false, limit: 64
      table.uuid :source_record_id, null: false
      table.uuid :brand_id
      table.uuid :branch_id
      table.uuid :user_id
      table.string :exception_code, null: false, limit: 80
      table.jsonb :source_snapshot, null: false, default: {}
      table.datetime :detected_at, null: false
      table.timestamps
    end
    add_index :workforce_authority_migration_exceptions,
      %i[source_type source_record_id exception_code], unique: true,
      name: :uq_workforce_authority_migration_exception
    add_index :workforce_authority_migration_exceptions,
      %i[brand_id exception_code], name: :ix_workforce_authority_migration_reconciliation
    add_check_constraint :workforce_authority_migration_exceptions,
      "jsonb_typeof(source_snapshot) = 'object'",
      name: :workforce_authority_migration_snapshot_object
  end

  def create_legacy_permission_profiles
    execute <<~SQL
      WITH candidate_profiles AS (
        SELECT brand_id, role_code
        FROM public.role_assignments
        WHERE role_code IN ('branch_manager', 'staff') AND brand_id IS NOT NULL
        UNION
        SELECT brand_id, role_code
        FROM public.workforce_access_invitations
        WHERE role_code IN ('branch_manager', 'staff')
        UNION
        SELECT brand_id, 'staff'::varchar AS role_code
        FROM public.workforce_invitation_delegations
      ), mappable_profiles AS (
        SELECT candidates.brand_id, candidates.role_code
        FROM candidate_profiles AS candidates
        WHERE EXISTS (
          SELECT 1 FROM public.brands WHERE id = candidates.brand_id
        ) AND EXISTS (
          SELECT 1 FROM public.owner_brand_assignments AS assignments
          WHERE assignments.brand_id = candidates.brand_id AND assignments.status = 'active'
        )
      )
      INSERT INTO public.permission_profiles (
        id, brand_id, name, description, status, lock_version, created_at, updated_at
      )
      SELECT DISTINCT
        md5(profiles.brand_id::text || ':legacy-permission-profile:' || profiles.role_code)::uuid,
        profiles.brand_id,
        CASE profiles.role_code
          WHEN 'branch_manager' THEN 'Legacy Branch Manager'
          ELSE 'Legacy Staff'
        END,
        'Exact, migration-owned capability projection of the retired RoleCode authority.',
        'active', 0, statement_timestamp(), statement_timestamp()
      FROM mappable_profiles AS profiles;

      INSERT INTO public.permission_profile_revisions (
        id, permission_profile_id, brand_id, version, status,
        created_by_owner_identity_id, published_at, created_at, updated_at
      )
      SELECT
        md5(profiles.id::text || ':legacy-published-revision:1')::uuid,
        profiles.id, profiles.brand_id, 1, 'published', owners.owner_identity_id,
        statement_timestamp(), statement_timestamp(), statement_timestamp()
      FROM public.permission_profiles AS profiles
      JOIN LATERAL (
        SELECT assignments.owner_identity_id
        FROM public.owner_brand_assignments AS assignments
        WHERE assignments.brand_id = profiles.brand_id AND assignments.status = 'active'
        ORDER BY assignments.assigned_at, assignments.id
        LIMIT 1
      ) AS owners ON true
      WHERE profiles.name IN ('Legacy Branch Manager', 'Legacy Staff');
    SQL

    insert_permission_grants("Legacy Staff", STAFF_CAPABILITIES)
    insert_permission_grants("Legacy Branch Manager", MANAGER_CAPABILITIES)

    execute <<~SQL
      INSERT INTO public.report_permission_grants (
        id, permission_profile_revision_id, report_category, period_scope,
        branch_scope, created_at, updated_at
      )
      SELECT gen_random_uuid(), revisions.id, 'all', 'daily', 'current_branch',
             statement_timestamp(), statement_timestamp()
      FROM public.permission_profile_revisions AS revisions
      JOIN public.permission_profiles AS profiles
        ON profiles.id = revisions.permission_profile_id
      WHERE profiles.name = 'Legacy Branch Manager';
    SQL
  end

  def insert_permission_grants(profile_name, capabilities)
    quoted = capabilities.map { |capability| connection.quote(capability) }.join(", ")
    execute <<~SQL
      INSERT INTO public.permission_grants (
        id, permission_profile_revision_id, capability_code, created_at, updated_at
      )
      SELECT gen_random_uuid(), revisions.id, capabilities.capability_code,
             statement_timestamp(), statement_timestamp()
      FROM public.permission_profile_revisions AS revisions
      JOIN public.permission_profiles AS profiles
        ON profiles.id = revisions.permission_profile_id
      CROSS JOIN unnest(ARRAY[#{quoted}]::varchar[]) AS capabilities(capability_code)
      WHERE profiles.name = #{connection.quote(profile_name)};
    SQL
  end

  def migrate_current_role_assignments
    execute <<~SQL
      WITH current_roles AS (
        SELECT roles.*,
               count(*) OVER (PARTITION BY roles.user_id, roles.branch_id) AS authority_count
        FROM public.role_assignments AS roles
        WHERE roles.role_code IN ('branch_manager', 'staff')
          AND roles.effective_from <= statement_timestamp()
          AND roles.terminated_at IS NULL
          AND (roles.effective_until IS NULL OR roles.effective_until > statement_timestamp())
      )
      INSERT INTO public.workforce_branch_memberships (
        id, user_id, brand_id, branch_id, permission_profile_revision_id,
        status, assigned_at, assigned_by_owner_identity_id, lock_version,
        created_at, updated_at
      )
      SELECT roles.id, roles.user_id, roles.brand_id, roles.branch_id, revisions.id,
             CASE users.status WHEN 'suspended' THEN 'suspended' ELSE 'active' END,
             roles.effective_from, owners.owner_identity_id, 0,
             roles.created_at, GREATEST(roles.updated_at, statement_timestamp())
      FROM current_roles AS roles
      JOIN public.users AS users
        ON users.id = roles.user_id AND users.brand_id = roles.brand_id
       AND users.status IN ('active', 'suspended')
      JOIN public.branches AS branches
        ON branches.id = roles.branch_id AND branches.brand_id = roles.brand_id
      JOIN public.permission_profiles AS profiles
        ON profiles.brand_id = roles.brand_id
       AND profiles.name = CASE roles.role_code
         WHEN 'branch_manager' THEN 'Legacy Branch Manager'
         ELSE 'Legacy Staff'
       END
      JOIN public.permission_profile_revisions AS revisions
        ON revisions.permission_profile_id = profiles.id AND revisions.version = 1
      JOIN LATERAL (
        SELECT assignments.owner_identity_id
        FROM public.owner_brand_assignments AS assignments
        WHERE assignments.brand_id = roles.brand_id AND assignments.status = 'active'
        ORDER BY assignments.assigned_at, assignments.id
        LIMIT 1
      ) AS owners ON true
      WHERE roles.authority_count = 1
        AND NOT EXISTS (
          SELECT 1 FROM public.workforce_branch_memberships AS memberships
          WHERE memberships.user_id = roles.user_id
            AND memberships.branch_id = roles.branch_id
            AND memberships.status IN ('active', 'suspended')
        );

      UPDATE public.users AS users
      SET classification = CASE WHEN EXISTS (
            SELECT 1
            FROM public.workforce_branch_memberships AS memberships
            JOIN public.permission_profile_revisions AS revisions
              ON revisions.id = memberships.permission_profile_revision_id
            JOIN public.permission_profiles AS profiles
              ON profiles.id = revisions.permission_profile_id
            WHERE memberships.user_id = users.id
              AND memberships.status IN ('active', 'suspended')
              AND profiles.name = 'Legacy Branch Manager'
          ) THEN 'manager' ELSE 'staff' END,
          updated_at = GREATEST(users.updated_at, statement_timestamp());
    SQL
  end

  def record_role_assignment_exceptions
    record_role_exception(
      "conflicting_active_assignments",
      <<~SQL.squish
        roles.role_code IN ('branch_manager', 'staff')
        AND roles.effective_from <= statement_timestamp()
        AND roles.terminated_at IS NULL
        AND (roles.effective_until IS NULL OR roles.effective_until > statement_timestamp())
        AND 1 < (
          SELECT count(*) FROM public.role_assignments AS conflicts
          WHERE conflicts.user_id = roles.user_id
            AND conflicts.branch_id = roles.branch_id
            AND conflicts.role_code IN ('branch_manager', 'staff')
            AND conflicts.effective_from <= statement_timestamp()
            AND conflicts.terminated_at IS NULL
            AND (conflicts.effective_until IS NULL
              OR conflicts.effective_until > statement_timestamp())
        )
      SQL
    )
    record_role_exception(
      "inactive_workforce_account",
      <<~SQL.squish
        roles.role_code IN ('branch_manager', 'staff')
        AND roles.effective_from <= statement_timestamp()
        AND roles.terminated_at IS NULL
        AND (roles.effective_until IS NULL OR roles.effective_until > statement_timestamp())
        AND EXISTS (SELECT 1 FROM public.users WHERE id = roles.user_id)
        AND NOT EXISTS (
          SELECT 1 FROM public.users AS users
          WHERE users.id = roles.user_id AND users.brand_id = roles.brand_id
            AND users.status IN ('active', 'suspended')
        )
      SQL
    )
    record_role_exception(
      "invalid_brand_branch_scope",
      <<~SQL.squish
        roles.role_code IN ('branch_manager', 'staff')
        AND roles.effective_from <= statement_timestamp()
        AND roles.terminated_at IS NULL
        AND (roles.effective_until IS NULL OR roles.effective_until > statement_timestamp())
        AND NOT EXISTS (
          SELECT 1 FROM public.branches AS branches
          WHERE branches.id = roles.branch_id AND branches.brand_id = roles.brand_id
        )
      SQL
    )
    record_role_exception(
      "missing_active_owner_assignment",
      <<~SQL.squish
        roles.role_code IN ('branch_manager', 'staff')
        AND roles.effective_from <= statement_timestamp()
        AND roles.terminated_at IS NULL
        AND (roles.effective_until IS NULL OR roles.effective_until > statement_timestamp())
        AND NOT EXISTS (
          SELECT 1 FROM public.owner_brand_assignments AS assignments
          WHERE assignments.brand_id = roles.brand_id AND assignments.status = 'active'
        )
      SQL
    )
    record_role_exception(
      "future_effective_assignment",
      "roles.role_code IN ('branch_manager', 'staff') " \
        "AND roles.effective_from > statement_timestamp()"
    )
    record_role_exception("legacy_owner_role_not_workforce", "roles.role_code = 'owner'")
  end

  def record_role_exception(code, predicate)
    execute <<~SQL
      INSERT INTO public.workforce_authority_migration_exceptions (
        id, source_type, source_record_id, brand_id, branch_id, user_id,
        exception_code, source_snapshot, detected_at, created_at, updated_at
      )
      SELECT gen_random_uuid(), 'role_assignment', roles.id, roles.brand_id,
             roles.branch_id, roles.user_id, #{connection.quote(code)},
             to_jsonb(roles), statement_timestamp(), statement_timestamp(), statement_timestamp()
      FROM public.role_assignments AS roles
      WHERE #{predicate}
      ON CONFLICT (source_type, source_record_id, exception_code) DO NOTHING;
    SQL
  end

  def contract_workforce_invitations
    remove_foreign_key :workforce_access_invitations,
      column: :created_role_assignment_id if
      foreign_key_exists?(:workforce_access_invitations, column: :created_role_assignment_id)
    add_column :workforce_access_invitations,
      :legacy_created_role_assignment_id, :uuid
    execute <<~SQL
      UPDATE public.workforce_access_invitations
      SET legacy_created_role_assignment_id = created_role_assignment_id
    SQL
    rename_column :workforce_access_invitations,
      :created_role_assignment_id, :created_membership_id

    remove_foreign_key :workforce_access_invitations,
      column: :invited_by_membership_id if
      foreign_key_exists?(:workforce_access_invitations, column: :invited_by_membership_id)
    rename_column :workforce_access_invitations,
      :invited_by_membership_id, :invited_by_owner_brand_assignment_id
    remove_check_constraint :workforce_access_invitations,
      name: :workforce_invitations_role_allowed,
      if_exists: true
    rename_column :workforce_access_invitations, :role_code, :legacy_role_code
    change_column_null :workforce_access_invitations, :legacy_role_code, true
    add_column :workforce_access_invitations, :classification, :string, limit: 24
    add_column :workforce_access_invitations,
      :permission_profile_revision_id, :uuid
    add_check_constraint :workforce_access_invitations,
      "classification IN ('manager', 'staff')",
      name: :workforce_invitations_classification_allowed
    execute <<~SQL
      ALTER TABLE public.workforce_access_invitations
        ADD CONSTRAINT workforce_invitations_current_authority_required
        CHECK (classification IS NOT NULL AND permission_profile_revision_id IS NOT NULL)
        NOT VALID;
    SQL
    execute <<~SQL
      ALTER TABLE public.workforce_access_invitations
        ADD CONSTRAINT fk_workforce_invitations_owner_assignment
        FOREIGN KEY (invited_by_owner_brand_assignment_id)
        REFERENCES public.owner_brand_assignments(id)
        ON DELETE RESTRICT NOT VALID;
    SQL
    add_foreign_key :workforce_access_invitations, :workforce_branch_memberships,
      column: :created_membership_id, on_delete: :restrict, validate: false
    add_foreign_key :workforce_access_invitations, :permission_profile_revisions,
      column: :permission_profile_revision_id, on_delete: :restrict, validate: false

    remove_foreign_key :workforce_invitation_delegations,
      column: :granted_by_membership_id if
      foreign_key_exists?(:workforce_invitation_delegations, column: :granted_by_membership_id)
    rename_column :workforce_invitation_delegations,
      :granted_by_membership_id, :granted_by_owner_brand_assignment_id
    add_column :workforce_invitation_delegations,
      :permission_profile_revision_id, :uuid
    execute <<~SQL
      ALTER TABLE public.workforce_invitation_delegations
        ADD CONSTRAINT workforce_delegations_current_authority_required
        CHECK (permission_profile_revision_id IS NOT NULL)
        NOT VALID;
      ALTER TABLE public.workforce_invitation_delegations
        ADD CONSTRAINT fk_workforce_delegations_owner_assignment
        FOREIGN KEY (granted_by_owner_brand_assignment_id)
        REFERENCES public.owner_brand_assignments(id)
        ON DELETE RESTRICT NOT VALID;
    SQL
    add_foreign_key :workforce_invitation_delegations, :permission_profile_revisions,
      column: :permission_profile_revision_id, on_delete: :restrict, validate: false
  end

  def migrate_workforce_invitations
    execute <<~SQL
      UPDATE public.workforce_access_invitations AS invitations
      SET classification = CASE invitations.legacy_role_code
            WHEN 'branch_manager' THEN 'manager'
            ELSE 'staff'
          END,
          permission_profile_revision_id = revisions.id,
          created_membership_id = CASE
            WHEN invitations.created_membership_id IS NULL OR EXISTS (
              SELECT 1 FROM public.workforce_branch_memberships AS memberships
              WHERE memberships.id = invitations.created_membership_id
            ) THEN invitations.created_membership_id
            ELSE NULL
          END,
          updated_at = GREATEST(invitations.updated_at, statement_timestamp())
      FROM public.permission_profiles AS profiles
      JOIN public.permission_profile_revisions AS revisions
        ON revisions.permission_profile_id = profiles.id AND revisions.version = 1
      WHERE invitations.legacy_role_code IN ('branch_manager', 'staff')
        AND profiles.brand_id = invitations.brand_id
        AND profiles.name = CASE invitations.legacy_role_code
          WHEN 'branch_manager' THEN 'Legacy Branch Manager'
          ELSE 'Legacy Staff'
        END
        AND EXISTS (
          SELECT 1 FROM public.branches AS branches
          WHERE branches.id = invitations.branch_id
            AND branches.brand_id = invitations.brand_id
        )
        AND (
          invitations.status <> 'pending'
          OR EXISTS (
            SELECT 1 FROM public.owner_brand_assignments AS assignments
            WHERE assignments.id = invitations.invited_by_owner_brand_assignment_id
              AND assignments.brand_id = invitations.brand_id
              AND assignments.status = 'active'
          )
        );

      INSERT INTO public.workforce_authority_migration_exceptions (
        id, source_type, source_record_id, brand_id, branch_id, user_id,
        exception_code, source_snapshot, detected_at, created_at, updated_at
      )
      SELECT gen_random_uuid(), 'workforce_access_invitation', invitations.id,
             invitations.brand_id, invitations.branch_id, invitations.created_user_id,
             CASE
               WHEN invitations.legacy_role_code = 'owner'
                 THEN 'legacy_owner_invitation_not_workforce'
               WHEN NOT EXISTS (
                 SELECT 1 FROM public.branches AS branches
                 WHERE branches.id = invitations.branch_id
                   AND branches.brand_id = invitations.brand_id
               ) THEN 'invalid_brand_branch_scope'
               WHEN invitations.status = 'pending' AND NOT EXISTS (
                 SELECT 1 FROM public.owner_brand_assignments AS assignments
                 WHERE assignments.id = invitations.invited_by_owner_brand_assignment_id
                   AND assignments.brand_id = invitations.brand_id
                   AND assignments.status = 'active'
               ) THEN 'invalid_pending_invitation_issuer'
               ELSE 'unmapped_legacy_invitation'
             END,
             to_jsonb(invitations), statement_timestamp(),
             statement_timestamp(), statement_timestamp()
      FROM public.workforce_access_invitations AS invitations
      WHERE invitations.classification IS NULL
         OR invitations.permission_profile_revision_id IS NULL
      ON CONFLICT (source_type, source_record_id, exception_code) DO NOTHING;
    SQL
  end

  def migrate_invitation_delegations
    execute <<~SQL
      UPDATE public.workforce_invitation_delegations AS delegations
      SET permission_profile_revision_id = revisions.id,
          updated_at = GREATEST(delegations.updated_at, statement_timestamp())
      FROM public.permission_profiles AS profiles
      JOIN public.permission_profile_revisions AS revisions
        ON revisions.permission_profile_id = profiles.id AND revisions.version = 1
      WHERE profiles.brand_id = delegations.brand_id
        AND profiles.name = 'Legacy Staff'
        AND EXISTS (
          SELECT 1 FROM public.branches AS branches
          WHERE branches.id = delegations.branch_id
            AND branches.brand_id = delegations.brand_id
        )
        AND (
          delegations.status <> 'active'
          OR (
            EXISTS (
              SELECT 1 FROM public.owner_brand_assignments AS assignments
              WHERE assignments.id = delegations.granted_by_owner_brand_assignment_id
                AND assignments.brand_id = delegations.brand_id
                AND assignments.status = 'active'
            )
            AND EXISTS (
              SELECT 1
              FROM public.workforce_branch_memberships AS memberships
              JOIN public.permission_profile_revisions AS manager_revisions
                ON manager_revisions.id = memberships.permission_profile_revision_id
              JOIN public.permission_profiles AS manager_profiles
                ON manager_profiles.id = manager_revisions.permission_profile_id
              WHERE memberships.user_id = delegations.manager_user_id
                AND memberships.brand_id = delegations.brand_id
                AND memberships.branch_id = delegations.branch_id
                AND memberships.status = 'active'
                AND manager_profiles.name = 'Legacy Branch Manager'
            )
          )
        );

      INSERT INTO public.workforce_authority_migration_exceptions (
        id, source_type, source_record_id, brand_id, branch_id, user_id,
        exception_code, source_snapshot, detected_at, created_at, updated_at
      )
      SELECT gen_random_uuid(), 'workforce_invitation_delegation', delegations.id,
             delegations.brand_id, delegations.branch_id, delegations.manager_user_id,
             'unmapped_legacy_delegation', to_jsonb(delegations), statement_timestamp(),
             statement_timestamp(), statement_timestamp()
      FROM public.workforce_invitation_delegations AS delegations
      WHERE delegations.permission_profile_revision_id IS NULL
      ON CONFLICT (source_type, source_record_id, exception_code) DO NOTHING;
    SQL
  end

  def contract_owner_assignment_references
    rename_column :platform_support_access_grants,
      :approved_by_membership_id, :approved_by_owner_brand_assignment_id
  end

  def replace_session_revocation_functions
    execute <<~SQL
      CREATE OR REPLACE FUNCTION public.identity_revoke_all_authentication_sessions(
        p_session_id uuid,
        p_session_secret character varying,
        p_reason character varying
      ) RETURNS integer
      LANGUAGE plpgsql SECURITY DEFINER
      SET search_path TO 'pg_catalog', 'pg_temp'
      AS $$
      DECLARE
        v_user_id uuid;
        v_user public.users%ROWTYPE;
        v_session public.authentication_sessions%ROWTYPE;
        v_now timestamptz := clock_timestamp();
        v_revoked integer;
      BEGIN
        IF p_session_id IS NULL OR p_session_secret IS NULL
          OR length(p_session_secret) NOT BETWEEN 32 AND 128
          OR p_reason IS NULL OR length(p_reason) NOT BETWEEN 1 AND 100 THEN
          RETURN 0;
        END IF;
        SELECT sessions.user_id INTO v_user_id
        FROM public.authentication_sessions AS sessions
        WHERE sessions.id = p_session_id;
        IF NOT FOUND THEN RETURN 0; END IF;
        SELECT users.* INTO v_user FROM public.users AS users
        WHERE users.id = v_user_id FOR SHARE;
        IF NOT FOUND OR v_user.status <> 'active' THEN RETURN 0; END IF;
        SELECT sessions.* INTO v_session
        FROM public.authentication_sessions AS sessions
        WHERE sessions.id = p_session_id AND sessions.user_id = v_user.id
        FOR UPDATE;
        IF NOT FOUND OR v_session.revoked_at IS NOT NULL
          OR v_now >= v_session.idle_expires_at
          OR v_now >= v_session.absolute_expires_at
          OR v_session.secret_verifier_digest <> encode(
            public.digest(convert_to(p_session_secret, 'UTF8'), 'sha256'), 'hex'
          ) THEN
          RETURN 0;
        END IF;
        UPDATE public.authentication_sessions
        SET revoked_at = v_now,
            revocation_reason = p_reason,
            lock_version = lock_version + 1,
            updated_at = GREATEST(v_now, updated_at + interval '1 microsecond')
        WHERE user_id = v_user.id AND revoked_at IS NULL;
        GET DIAGNOSTICS v_revoked = ROW_COUNT;
        RETURN v_revoked;
      END;
      $$;

      CREATE OR REPLACE FUNCTION public.identity_revoke_sessions_after_user_security_change()
      RETURNS trigger
      LANGUAGE plpgsql
      SET search_path TO 'pg_catalog', 'public'
      AS $$
      DECLARE
        reason text;
        revoked_time timestamptz;
      BEGIN
        IF NEW.encrypted_password IS DISTINCT FROM OLD.encrypted_password THEN
          reason := 'credential_changed';
        ELSIF NEW.status IS DISTINCT FROM OLD.status AND NEW.status <> 'active' THEN
          reason := 'account_' || NEW.status;
        ELSE
          RETURN NEW;
        END IF;
        revoked_time := statement_timestamp();
        UPDATE public.authentication_sessions
        SET revoked_at = COALESCE(revoked_at, revoked_time),
            revocation_reason = COALESCE(revocation_reason, reason),
            updated_at = CASE WHEN revoked_at IS NULL THEN revoked_time ELSE updated_at END
        WHERE user_id = NEW.id AND revoked_at IS NULL;
        RETURN NEW;
      END;
      $$;
    SQL
  end

  def replace_operational_authority_functions
    replace_boolean_authority_function(
      :payment_financial_authority_is_current,
      %w[
        pos.payments.cash.confirm
        pos.payments.evidence.submit
        pos.payments.bank.observe
        pos.payments.reconciliation.approve
      ]
    )
    replace_boolean_authority_function(
      :payment_refund_authority_is_current,
      %w[
        pos.payments.refund.request
        pos.payments.refund.approve
        pos.payments.refund.execute
      ]
    )
    replace_boolean_authority_function(
      :payment_review_authority_is_current,
      %w[pos.payments.review.read]
    )
    replace_boolean_authority_function(
      :reporting_daily_close_authority_is_current,
      %w[
        pos.reporting.daily_close.read
        pos.reporting.daily_close.prepare
        pos.reporting.daily_close.finalize
      ]
    )
    replace_order_open_function
    replace_preparation_open_function
    replace_cash_refund_custody_function
  end

  def replace_boolean_authority_function(name, capabilities)
    execute "DROP FUNCTION IF EXISTS public.#{name}(#{AUTHORITY_SIGNATURE})"
    quoted_capabilities = capabilities.map { |value| connection.quote(value) }.join(", ")
    execute <<~SQL
      CREATE FUNCTION public.#{name}(
        p_session_secret character varying,
        p_actor_id uuid,
        p_brand_id uuid,
        p_branch_id uuid,
        p_session_id uuid,
        p_correlation_id uuid,
        p_capability character varying,
        p_authority_kind character varying,
        p_membership_reference uuid,
        p_employee_reference uuid,
        p_assurance_reference uuid,
        p_authorized_at timestamp with time zone
      ) RETURNS boolean
      LANGUAGE sql STABLE SECURITY DEFINER
      SET search_path TO 'pg_catalog', 'pg_temp'
      AS $$
        SELECT p_correlation_id IS NOT NULL
          AND p_capability IN (#{quoted_capabilities})
          AND p_authority_kind = 'permission_profile'
          AND p_employee_reference IS NULL
          AND p_assurance_reference = p_membership_reference
          AND public.access_control_permission_profile_authority_is_current(
            p_session_secret,
            p_actor_id,
            p_brand_id,
            p_branch_id,
            p_session_id,
            p_capability,
            p_membership_reference,
            p_authorized_at
          );
      $$;
    SQL
  end

  def replace_order_open_function
    execute <<~SQL
      CREATE OR REPLACE FUNCTION public.order_open_commercial_transition(
        p_operation_type character varying, p_session_secret character varying,
        p_brand_id uuid, p_branch_id uuid, p_order_id uuid, p_order_item_id uuid,
        p_actor_id uuid, p_session_id uuid, p_correlation_id uuid,
        p_capability character varying, p_authority_kind character varying,
        p_role_assignment_reference uuid, p_employee_reference uuid,
        p_assurance_reference uuid, p_authorized_at timestamp with time zone,
        p_idempotency_key character varying, p_request_fingerprint character varying
      ) RETURNS uuid
      LANGUAGE plpgsql SECURITY DEFINER
      SET search_path TO 'pg_catalog', 'pg_temp'
      AS $$
      DECLARE
        context_id uuid := gen_random_uuid();
        opening_order_version integer;
      BEGIN
        IF p_operation_type NOT IN (
          'draft_create', 'item_add', 'item_update', 'item_remove', 'draft_reprice', 'confirm'
        )
          OR p_capability <> (CASE p_operation_type
            WHEN 'draft_create' THEN 'pos.orders.create'
            WHEN 'confirm' THEN 'pos.orders.confirm'
            ELSE 'pos.orders.update'
          END)
          OR p_authority_kind <> 'permission_profile'
          OR p_employee_reference IS NOT NULL
          OR p_assurance_reference IS DISTINCT FROM p_role_assignment_reference
          OR NOT public.access_control_permission_profile_authority_is_current(
            p_session_secret, p_actor_id, p_brand_id, p_branch_id,
            p_session_id, p_capability, p_role_assignment_reference, p_authorized_at
          ) THEN
          RAISE EXCEPTION 'Order commercial operation is not approved' USING ERRCODE = '42501';
        END IF;

        PERFORM 1 FROM public.branches AS branches
        JOIN public.brands AS brands ON brands.id = branches.brand_id
        WHERE branches.id = p_branch_id AND brands.id = p_brand_id;
        IF NOT FOUND THEN
          RAISE EXCEPTION 'Order transition Branch scope is invalid' USING ERRCODE = '42501';
        END IF;

        IF p_operation_type = 'draft_create' THEN
          IF p_order_item_id IS NOT NULL OR EXISTS (
            SELECT 1 FROM public.orders WHERE id = p_order_id
          ) OR EXISTS (
            SELECT 1 FROM public.orders
            WHERE branch_id = p_branch_id AND creation_idempotency_key = p_idempotency_key
          ) THEN
            RAISE EXCEPTION 'Draft creation transition scope is invalid' USING ERRCODE = '42501';
          END IF;
        ELSE
          SELECT orders.lock_version INTO opening_order_version
          FROM public.orders AS orders
          WHERE orders.id = p_order_id AND orders.branch_id = p_branch_id
            AND orders.status = 'draft' AND orders.commercial_schema_version = 2
          FOR UPDATE;
          IF NOT FOUND THEN
            RAISE EXCEPTION 'Order transition scope is invalid' USING ERRCODE = '42501';
          END IF;
          IF p_operation_type IN ('item_update', 'item_remove') THEN
            IF p_order_item_id IS NULL THEN
              RAISE EXCEPTION 'Order transition Item identity is required' USING ERRCODE = '42501';
            END IF;
            PERFORM 1 FROM public.order_items AS items
            WHERE items.id = p_order_item_id AND items.order_id = p_order_id FOR UPDATE;
            IF NOT FOUND THEN
              RAISE EXCEPTION 'Order transition item scope is invalid' USING ERRCODE = '42501';
            END IF;
          ELSIF p_operation_type = 'item_add' THEN
            IF p_order_item_id IS NULL OR EXISTS (
              SELECT 1 FROM public.order_item_ownerships
              WHERE order_item_id = p_order_item_id
            ) THEN
              RAISE EXCEPTION 'Item-add transition identity is invalid' USING ERRCODE = '42501';
            END IF;
          ELSIF p_order_item_id IS NOT NULL THEN
            RAISE EXCEPTION 'Order-level transition must not name an Item' USING ERRCODE = '42501';
          END IF;
        END IF;

        INSERT INTO public.order_commercial_transition_contexts (
          id, backend_pid, transaction_id, operation_type, capability, authority_kind,
          brand_id, branch_id, order_id, order_item_id, actor_id, session_id,
          correlation_id, role_assignment_reference, employee_reference, assurance_reference,
          idempotency_key, request_fingerprint, authorized_at, opened_at, authorization_locked,
          order_version_at_open
        ) VALUES (
          context_id, pg_backend_pid(), txid_current(), p_operation_type, p_capability,
          p_authority_kind, p_brand_id, p_branch_id, p_order_id, p_order_item_id,
          p_actor_id, p_session_id, p_correlation_id, p_role_assignment_reference,
          p_employee_reference, p_assurance_reference, p_idempotency_key,
          p_request_fingerprint, p_authorized_at, statement_timestamp(), true,
          opening_order_version
        );
        RETURN context_id;
      EXCEPTION WHEN no_data_found OR too_many_rows THEN
        RAISE EXCEPTION 'One exact Order authorization context is required'
          USING ERRCODE = '42501';
      END;
      $$;
    SQL
  end

  def replace_preparation_open_function
    execute <<~SQL
      CREATE OR REPLACE FUNCTION public.preparation_open_execution_transition(
        p_operation_type character varying, p_session_secret character varying,
        p_brand_id uuid, p_branch_id uuid, p_ticket_id uuid, p_item_id uuid,
        p_actor_id uuid, p_session_id uuid, p_correlation_id uuid,
        p_capability character varying, p_authority_kind character varying,
        p_role_assignment_reference uuid, p_employee_reference uuid,
        p_assurance_reference uuid, p_authorized_at timestamp with time zone,
        p_idempotency_key character varying, p_request_fingerprint character varying,
        p_before_state jsonb
      ) RETURNS uuid
      LANGUAGE plpgsql SECURITY DEFINER
      SET search_path TO 'pg_catalog', 'pg_temp'
      AS $$
      DECLARE
        v_context_id uuid := public.gen_random_uuid();
      BEGIN
        IF p_operation_type NOT IN ('item_start', 'item_complete', 'ticket_complete')
          OR p_capability <> 'pos.preparation.work.execute'
          OR p_authority_kind <> 'permission_profile'
          OR p_employee_reference IS NOT NULL
          OR p_assurance_reference IS DISTINCT FROM p_role_assignment_reference
          OR (p_operation_type = 'ticket_complete') IS DISTINCT FROM (p_item_id IS NULL)
          OR p_request_fingerprint !~ '^[0-9a-f]{64}$'
          OR jsonb_typeof(p_before_state) <> 'object'
          OR char_length(p_idempotency_key) NOT BETWEEN 16 AND 200
          OR NOT public.access_control_permission_profile_authority_is_current(
            p_session_secret, p_actor_id, p_brand_id, p_branch_id,
            p_session_id, p_capability, p_role_assignment_reference, p_authorized_at
          ) THEN
          RAISE EXCEPTION 'Preparation execution operation is not approved'
            USING ERRCODE = '42501';
        END IF;

        PERFORM 1 FROM public.preparation_tickets AS tickets
        WHERE tickets.id = p_ticket_id AND tickets.brand_id = p_brand_id
          AND tickets.branch_id = p_branch_id FOR UPDATE;
        IF NOT FOUND THEN
          RAISE EXCEPTION 'Preparation execution Ticket scope is invalid' USING ERRCODE = '42501';
        END IF;
        IF p_item_id IS NOT NULL THEN
          PERFORM 1 FROM public.preparation_items AS items
          WHERE items.id = p_item_id AND items.preparation_ticket_id = p_ticket_id FOR UPDATE;
          IF NOT FOUND THEN
            RAISE EXCEPTION 'Preparation execution Item scope is invalid' USING ERRCODE = '42501';
          END IF;
        END IF;

        INSERT INTO public.preparation_transition_contexts (
          id, backend_pid, transaction_id, context_kind, operation_type,
          brand_id, branch_id, preparation_ticket_id, preparation_item_id,
          actor_id, session_id, correlation_id, capability, authority_kind,
          role_assignment_reference, employee_reference, assurance_reference,
          idempotency_key, request_fingerprint, before_state, opened_at
        ) VALUES (
          v_context_id, pg_backend_pid(), txid_current(), 'execution', p_operation_type,
          p_brand_id, p_branch_id, p_ticket_id, p_item_id, p_actor_id, p_session_id,
          p_correlation_id, p_capability, p_authority_kind, p_role_assignment_reference,
          p_employee_reference, p_assurance_reference, p_idempotency_key,
          p_request_fingerprint, p_before_state, statement_timestamp()
        );
        RETURN v_context_id;
      EXCEPTION WHEN no_data_found OR too_many_rows THEN
        RAISE EXCEPTION 'One exact Preparation execution authorization is required'
          USING ERRCODE = '42501';
      END;
      $$;
    SQL
  end

  def replace_cash_refund_custody_function
    execute <<~SQL
      CREATE OR REPLACE FUNCTION public.enforce_cash_refund_custody()
      RETURNS trigger
      LANGUAGE plpgsql
      SET search_path TO 'pg_catalog', 'pg_temp'
      AS $$
      BEGIN
        IF NEW.movement_type = 'cash_refund'
          AND NOT EXISTS (
            SELECT 1 FROM public.cash_sessions AS sessions
            WHERE sessions.id = NEW.cash_session_id
              AND sessions.status = 'open'
              AND sessions.custodian_actor_id = NEW.actor_id
          )
          AND NOT EXISTS (
            SELECT 1 FROM public.payment_refund_execution_attempts AS attempts
            WHERE attempts.id = NEW.source_id
              AND NEW.source_type = 'refund_execution'
              AND attempts.actor_id = NEW.actor_id
              AND attempts.authority_kind = 'permission_profile'
          ) THEN
          RAISE EXCEPTION 'Cash Refund executor needs custody or an explicit recovery grant'
            USING ERRCODE = '23514';
        END IF;
        RETURN NEW;
      END;
      $$;
    SQL
  end

  def contract_operational_authority_constraints
    replace_check_constraint(
      :order_commercial_transition_contexts,
      :order_commercial_transition_contexts_authority_valid,
      "authority_kind = 'permission_profile'"
    )
    replace_check_constraint(
      :order_repricing_acceptances,
      :order_repricing_acceptances_authority_valid,
      "capability = 'pos.orders.update' AND authority_kind = 'permission_profile'"
    )
    replace_check_constraint(
      :payment_refund_approvals,
      :payment_refund_approvals_elevated_authority,
      "authority_kind = 'permission_profile'"
    )
    replace_check_constraint(
      :payment_settlement_transition_contexts,
      :payment_settlement_transition_authority_valid,
      <<~SQL.squish
        authority_kind = 'permission_profile'
        AND expected_attempt_status IN ('succeeded', 'failed')
        AND producer = 'payments.confirm_settlement'
        AND (
          (payment_method = 'cash' AND capability = 'pos.payments.cash.confirm'
            AND reconciliation_case_id IS NULL)
          OR
          (payment_method = 'bank_transfer'
            AND capability = 'pos.payments.reconciliation.approve'
            AND reconciliation_case_id IS NOT NULL
            AND expected_attempt_status = 'succeeded')
        )
      SQL
    )

    execute <<~SQL
      ALTER TABLE public.preparation_transition_contexts
        DROP CONSTRAINT IF EXISTS preparation_transition_contexts_shape;
      ALTER TABLE public.preparation_transition_contexts
        ADD CONSTRAINT preparation_transition_contexts_shape CHECK (
          (context_kind = 'intake'
            AND operation_type = 'dispatch_accept'
            AND outbox_event_id IS NOT NULL
            AND preparation_dispatch_id IS NOT NULL
            AND dispatch_attempt_id IS NOT NULL
            AND lease_token IS NOT NULL
            AND actor_id IS NULL
            AND session_id IS NULL
            AND capability IS NULL
            AND idempotency_key IS NULL
            AND request_fingerprint IS NULL
            AND before_state IS NULL)
          OR
          (context_kind = 'execution'
            AND operation_type IN ('item_start', 'item_complete', 'ticket_complete')
            AND brand_id IS NOT NULL
            AND branch_id IS NOT NULL
            AND preparation_ticket_id IS NOT NULL
            AND actor_id IS NOT NULL
            AND session_id IS NOT NULL
            AND correlation_id IS NOT NULL
            AND capability = 'pos.preparation.work.execute'
            AND authority_kind = 'permission_profile'
            AND role_assignment_reference IS NOT NULL
            AND idempotency_key IS NOT NULL
            AND request_fingerprint ~ '^[0-9a-f]{64}$'
            AND jsonb_typeof(before_state) = 'object'
            AND ((operation_type = 'ticket_complete' AND preparation_item_id IS NULL)
              OR (operation_type IN ('item_start', 'item_complete')
                AND preparation_item_id IS NOT NULL)))
        );
    SQL
  end

  def replace_check_constraint(table, name, expression)
    execute <<~SQL
      ALTER TABLE #{quote_table_name(table)}
        DROP CONSTRAINT IF EXISTS #{quote_column_name(name)};
      ALTER TABLE #{quote_table_name(table)}
        ADD CONSTRAINT #{quote_column_name(name)} CHECK (#{expression});
    SQL
  end

  def remove_business_authentication_functions
    execute <<~SQL
      DO $contract$
      DECLARE
        function_record record;
      BEGIN
        FOR function_record IN
          SELECT procedure_definition.oid::regprocedure AS signature
          FROM pg_proc AS procedure_definition
          JOIN pg_namespace AS namespace
            ON namespace.oid = procedure_definition.pronamespace
          WHERE namespace.nspname = 'public'
            AND (
              procedure_definition.proname LIKE 'identity_business_webauthn_%'
              OR procedure_definition.proname IN (
                'identity_consume_business_action_assurance',
                'identity_issue_webauthn_session',
                'identity_protect_business_authentication_history',
                'identity_protect_role_assignment',
                'identity_protect_session_mfa_assurance'
              )
            )
        LOOP
          EXECUTE format('DROP FUNCTION %s CASCADE', function_record.signature);
        END LOOP;
      END
      $contract$;
    SQL
  end

  def archive_legacy_authority_tables
    LEGACY_TABLES.each do |table|
      next unless table_exists?(table)

      rename_table table, "legacy_#{table}"
    end

    execute <<~SQL
      CREATE FUNCTION public.identity_protect_legacy_authority_evidence() RETURNS trigger
      LANGUAGE plpgsql
      SET search_path TO pg_catalog, pg_temp
      AS $function$
      BEGIN
        RAISE EXCEPTION 'Legacy workforce authority evidence is immutable'
          USING ERRCODE = '23514';
      END
      $function$;
    SQL

    LEGACY_TABLES.each do |table|
      archived_table = "legacy_#{table}"
      next unless table_exists?(archived_table)

      execute <<~SQL
        CREATE TRIGGER #{quote_column_name("#{archived_table}_immutable")}
        BEFORE UPDATE OR DELETE OR TRUNCATE ON #{quote_table_name(archived_table)}
        FOR EACH STATEMENT
        EXECUTE FUNCTION public.identity_protect_legacy_authority_evidence();
        REVOKE INSERT, UPDATE, DELETE, TRUNCATE ON #{quote_table_name(archived_table)} FROM PUBLIC;
      SQL
    end
  end
end
