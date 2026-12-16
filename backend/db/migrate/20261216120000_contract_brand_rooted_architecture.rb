class ContractBrandRootedArchitecture < ActiveRecord::Migration[8.1]
  OBSOLETE_OWNER_TABLES = %w[
    owner_webauthn_ceremonies
    owner_webauthn_credentials
  ].freeze

  OBSOLETE_FUNCTIONS = %w[
    identity_revoke_business_webauthn_for_recovery
    platform_protect_brand_owner_membership
    platform_validate_brand_anchor
    platform_validate_owner_decision
  ].freeze

  def up
    affected_functions = capture_affected_functions
    affected_triggers = capture_affected_triggers(affected_functions.pluck("oid"))

    drop_affected_functions(affected_functions)
    drop_obsolete_owner_tables
    remove_organization_foreign_keys
    contract_tenant_columns
    contract_owner_authority_columns
    preserve_owner_governance_history
    remove_organization_root
    rename_audit_evidence_tables
    normalize_schema_object_names
    establish_brand_and_branch_integrity
    restore_affected_functions(affected_functions)
    restore_affected_triggers(affected_triggers)
  end

  def down
    raise ActiveRecord::IrreversibleMigration,
      "Organization contraction cannot be reversed without restoring the prior tenant hierarchy"
  end

  private

  def capture_affected_functions
    select_all(<<~SQL)
      SELECT
        procedures.oid::text AS oid,
        procedures.oid::regprocedure::text AS signature,
        procedures.proname AS name,
        pg_get_functiondef(procedures.oid) AS definition
      FROM pg_proc AS procedures
      JOIN pg_namespace AS namespaces ON namespaces.oid = procedures.pronamespace
      WHERE namespaces.nspname = 'public'
        AND procedures.prokind = 'f'
        AND (
          pg_get_functiondef(procedures.oid) ILIKE '%organization%'
          OR pg_get_functiondef(procedures.oid) ILIKE '%owner_membership%'
          OR procedures.proname = ANY (ARRAY[#{OBSOLETE_FUNCTIONS.map { |name| quote(name) }.join(", ")}])
        )
      ORDER BY procedures.oid
    SQL
  end

  def capture_affected_triggers(function_oids)
    return [] if function_oids.empty?

    select_all(<<~SQL)
      SELECT
        triggers.tgname AS name,
        procedures.proname AS function_name,
        pg_get_triggerdef(triggers.oid, true) AS definition
      FROM pg_trigger AS triggers
      JOIN pg_proc AS procedures ON procedures.oid = triggers.tgfoid
      WHERE NOT triggers.tgisinternal
        AND procedures.oid IN (#{function_oids.map { |oid| Integer(oid) }.join(", ")})
      ORDER BY triggers.oid
    SQL
  end

  def drop_affected_functions(functions)
    functions.each do |function|
      execute "DROP FUNCTION IF EXISTS #{function.fetch('signature')} CASCADE"
    end
  end

  def drop_obsolete_owner_tables
    OBSOLETE_OWNER_TABLES.each do |table|
      execute "DROP TABLE IF EXISTS #{quote_table_name(table)} CASCADE"
    end

    return unless table_exists?(:owner_authentication_sessions)

    remove_column :owner_authentication_sessions, :authenticated_credential_id,
      if_exists: true
  end

  def remove_organization_foreign_keys
    foreign_keys = select_all(<<~SQL)
      SELECT
        constraints.conrelid::regclass::text AS table_name,
        constraints.conname AS constraint_name
      FROM pg_constraint AS constraints
      WHERE constraints.contype = 'f'
        AND constraints.confrelid = 'public.organizations'::regclass
    SQL

    foreign_keys.each do |foreign_key|
      execute <<~SQL
        ALTER TABLE #{foreign_key.fetch('table_name')}
        DROP CONSTRAINT #{quote_column_name(foreign_key.fetch('constraint_name'))}
      SQL
    end
  end

  def contract_tenant_columns
    tenant_tables = select_values(<<~SQL)
      SELECT columns.table_name
      FROM information_schema.columns AS columns
      WHERE columns.table_schema = 'public'
        AND columns.column_name = 'organization_id'
      ORDER BY columns.table_name
    SQL

    tenant_tables.each do |table|
      if table == "brands" || column_exists?(table, :brand_id)
        execute <<~SQL
          ALTER TABLE #{quote_table_name(table)}
          DROP COLUMN organization_id CASCADE
        SQL
        next
      end

      execute <<~SQL
        UPDATE #{quote_table_name(table)} AS tenant_records
        SET organization_id = organizations.brand_id
        FROM public.organizations AS organizations
        WHERE tenant_records.organization_id = organizations.id
      SQL
      rename_column table, :organization_id, :brand_id
    end
  end

  def contract_owner_authority_columns
    owner_membership_columns = select_all(<<~SQL)
      SELECT columns.table_name, columns.column_name
      FROM information_schema.columns AS columns
      WHERE columns.table_schema = 'public'
        AND columns.column_name ILIKE '%owner_membership%'
      ORDER BY columns.table_name, columns.ordinal_position
    SQL

    owner_membership_columns.each do |column|
      table = column.fetch("table_name")
      old_name = column.fetch("column_name")
      new_name = old_name.gsub("owner_membership", "owner_assignment")
      rename_column table, old_name, new_name
    end
  end

  def preserve_owner_governance_history
    execute <<~SQL
      ALTER TABLE public.owner_membership_proposals
        DISABLE TRIGGER owner_membership_proposals_protect_history;
      ALTER TABLE public.owner_membership_decisions
        DISABLE TRIGGER owner_membership_decisions_immutable;
    SQL

    rename_column :owner_membership_proposals, :target_membership_id,
      :target_assignment_id
    rename_column :owner_membership_proposals, :eligible_membership_ids,
      :eligible_assignment_ids
    rename_column :owner_membership_decisions, :decider_membership_id,
      :decider_assignment_id
    rename_column :owner_invitations, :membership_proposal_id,
      :owner_assignment_proposal_id

    rename_table :brand_owner_memberships, :owner_assignment_history
    rename_table :owner_membership_proposals, :owner_assignment_proposals
    rename_table :owner_membership_decisions, :owner_assignment_decisions

    add_column :owner_assignment_proposals, :legacy_target_assignment_evidence_id, :uuid
    add_column :owner_assignment_proposals, :legacy_eligible_assignment_evidence_ids,
      :jsonb, null: false, default: []
    add_column :owner_assignment_decisions, :legacy_decider_assignment_evidence_id, :uuid

    execute <<~SQL
      UPDATE public.owner_assignment_proposals
      SET legacy_target_assignment_evidence_id = target_assignment_id,
          legacy_eligible_assignment_evidence_ids = eligible_assignment_ids;

      UPDATE public.owner_assignment_decisions
      SET legacy_decider_assignment_evidence_id = decider_assignment_id;
    SQL

    remove_check_constraint :owner_assignment_proposals,
      name: :owner_membership_proposals_threshold_valid
    add_check_constraint :owner_assignment_proposals,
      "approval_threshold >= 0 AND approval_threshold <= GREATEST(" \
        "jsonb_array_length(eligible_assignment_ids), " \
        "jsonb_array_length(legacy_eligible_assignment_evidence_ids))",
      name: :owner_membership_proposals_threshold_valid

    execute <<~SQL
      DO $governance_mapping$
      BEGIN
        IF EXISTS (
          SELECT 1
          FROM public.owner_assignment_proposals AS proposals
          WHERE proposals.status IN ('pending', 'awaiting_root', 'scheduled', 'under_review')
            AND (
              (proposals.target_assignment_id IS NOT NULL AND NOT EXISTS (
                SELECT 1 FROM public.owner_brand_assignments AS assignments
                WHERE assignments.id = proposals.target_assignment_id
              ))
              OR EXISTS (
                SELECT 1
                FROM jsonb_array_elements_text(proposals.eligible_assignment_ids) AS eligible(id)
                WHERE NOT EXISTS (
                  SELECT 1 FROM public.owner_brand_assignments AS assignments
                  WHERE assignments.id = eligible.id::uuid
                )
              )
            )
        ) THEN
          RAISE EXCEPTION 'Owner governance migration blocked: an active proposal cannot be mapped to Owner Brand Assignments';
        END IF;
      END
      $governance_mapping$;

      UPDATE public.owner_assignment_proposals AS proposals
      SET target_assignment_id = NULL
      WHERE target_assignment_id IS NOT NULL
        AND NOT EXISTS (
          SELECT 1 FROM public.owner_brand_assignments AS assignments
          WHERE assignments.id = proposals.target_assignment_id
        );

      UPDATE public.owner_assignment_proposals AS proposals
      SET eligible_assignment_ids = COALESCE((
        SELECT jsonb_agg(eligible.id ORDER BY eligible.ordinality)
        FROM jsonb_array_elements_text(proposals.eligible_assignment_ids)
          WITH ORDINALITY AS eligible(id, ordinality)
        WHERE EXISTS (
          SELECT 1 FROM public.owner_brand_assignments AS assignments
          WHERE assignments.id = eligible.id::uuid
        )
      ), '[]'::jsonb);

      UPDATE public.owner_assignment_decisions AS decisions
      SET decider_assignment_id = NULL
      WHERE decider_assignment_id IS NOT NULL
        AND NOT EXISTS (
          SELECT 1 FROM public.owner_brand_assignments AS assignments
          WHERE assignments.id = decisions.decider_assignment_id
        );
    SQL

    execute <<~SQL
      ALTER TABLE public.owner_assignment_proposals
        ENABLE TRIGGER owner_membership_proposals_protect_history;
      ALTER TABLE public.owner_assignment_decisions
        ENABLE TRIGGER owner_membership_decisions_immutable;
    SQL

    remove_foreign_key :owner_assignment_proposals, column: :target_assignment_id
    remove_foreign_key :owner_assignment_decisions, column: :decider_assignment_id
    add_foreign_key :owner_assignment_proposals, :owner_brand_assignments,
      column: :target_assignment_id, on_delete: :restrict
    add_foreign_key :owner_assignment_decisions, :owner_brand_assignments,
      column: :decider_assignment_id, on_delete: :restrict
    add_foreign_key :owner_assignment_proposals, :owner_assignment_history,
      column: :legacy_target_assignment_evidence_id, on_delete: :restrict,
      name: :fk_owner_proposals_legacy_assignment_evidence
    add_foreign_key :owner_assignment_decisions, :owner_assignment_history,
      column: :legacy_decider_assignment_evidence_id, on_delete: :restrict,
      name: :fk_owner_decisions_legacy_assignment_evidence

    add_column :owner_brand_assignments, :suspension_proposal_id, :uuid
    add_foreign_key :owner_brand_assignments, :owner_assignment_proposals,
      column: :suspension_proposal_id, on_delete: :restrict

    remove_check_constraint :owner_brand_assignments,
      name: :owner_brand_assignments_actor_type
    add_check_constraint :owner_brand_assignments,
      "assigned_by_type IN ('platform_root', 'owner_governance', 'system_migration')",
      name: :owner_brand_assignments_actor_type

    execute <<~SQL
      CREATE FUNCTION public.identity_protect_owner_assignment_history() RETURNS trigger
      LANGUAGE plpgsql SET search_path TO pg_catalog, public AS $function$
      BEGIN
        RAISE EXCEPTION USING ERRCODE = 'P0001',
          MESSAGE = 'Legacy Owner assignment evidence is immutable';
      END
      $function$;

      CREATE TRIGGER owner_assignment_history_immutable
      BEFORE UPDATE OR DELETE ON public.owner_assignment_history
      FOR EACH ROW EXECUTE FUNCTION public.identity_protect_owner_assignment_history();
    SQL

    install_owner_governance_guards
  end

  def install_owner_governance_guards
    execute <<~SQL
      CREATE FUNCTION public.identity_validate_owner_assignment_decision() RETURNS trigger
      LANGUAGE plpgsql
      SECURITY INVOKER
      SET search_path TO pg_catalog, public
      AS $function$
      DECLARE
        proposal public.owner_assignment_proposals%ROWTYPE;
        assignment public.owner_brand_assignments%ROWTYPE;
      BEGIN
        SELECT * INTO STRICT proposal
        FROM public.owner_assignment_proposals
        WHERE id = NEW.proposal_id;

        IF NEW.assurance_level = 'legacy_unrecorded' THEN
          RETURN NEW;
        ELSIF NEW.decider_type = 'brand_owner' THEN
          IF NEW.decider_assignment_id IS NULL
            OR NEW.assurance_level <> 'owner_session'
            OR proposal.status NOT IN ('pending', 'awaiting_root', 'under_review')
            OR NOT (proposal.eligible_assignment_ids ? NEW.decider_assignment_id::text) THEN
            RAISE EXCEPTION USING ERRCODE = '23514',
              MESSAGE = 'Owner decision lacks eligible Assignment evidence';
          END IF;

          SELECT * INTO STRICT assignment
          FROM public.owner_brand_assignments
          WHERE id = NEW.decider_assignment_id;
          IF assignment.owner_identity_id = proposal.target_owner_identity_id
            OR assignment.brand_id <> proposal.brand_id
            OR assignment.status <> 'active'
            OR NEW.decider_id <> assignment.owner_identity_id THEN
            RAISE EXCEPTION USING ERRCODE = '23514',
              MESSAGE = 'Owner decision scope, status, or self-approval is invalid';
          END IF;
        ELSIF NEW.decider_type = 'platform_root' THEN
          IF NEW.decider_assignment_id IS NOT NULL
            OR NEW.assurance_level <> 'root_step_up'
            OR NOT (
              (proposal.root_countersign_required
                AND proposal.status = 'awaiting_root'
                AND NEW.decision IN ('approve', 'reject'))
              OR
              (proposal.action = 'depart'
                AND proposal.status IN ('pending', 'scheduled')
                AND NEW.decision = 'reject')
            ) THEN
            RAISE EXCEPTION USING ERRCODE = '23514',
              MESSAGE = 'Root countersign or departure-veto evidence is invalid';
          END IF;
        ELSE
          RAISE EXCEPTION USING ERRCODE = '23514',
            MESSAGE = 'Owner governance decision actor is invalid';
        END IF;
        RETURN NEW;
      EXCEPTION WHEN no_data_found OR too_many_rows THEN
        RAISE EXCEPTION USING ERRCODE = '23514',
          MESSAGE = 'Owner governance decision references invalid evidence';
      END
      $function$;

      CREATE TRIGGER owner_assignment_decisions_validate
      BEFORE INSERT ON public.owner_assignment_decisions
      FOR EACH ROW EXECUTE FUNCTION public.identity_validate_owner_assignment_decision();

      CREATE FUNCTION public.identity_protect_current_owner_assignment() RETURNS trigger
      LANGUAGE plpgsql
      SECURITY INVOKER
      SET search_path TO pg_catalog, public
      AS $function$
      DECLARE
        matching_proposal boolean;
        other_active integer;
      BEGIN
        IF TG_OP = 'DELETE' THEN
          RAISE EXCEPTION USING ERRCODE = '23514',
            MESSAGE = 'Current Owner Assignment evidence cannot be deleted';
        END IF;

        IF TG_OP = 'INSERT' THEN
          IF NEW.assigned_by_type = 'platform_root' THEN
            SELECT EXISTS (
              SELECT 1 FROM public.owner_invitations AS invitations
              WHERE invitations.brand_id = NEW.brand_id
                AND invitations.owner_identity_id = NEW.owner_identity_id
                AND invitations.invited_by_type = 'platform_root'
                AND invitations.invited_by_id = NEW.assigned_by_id
                AND invitations.owner_assignment_proposal_id IS NULL
                AND invitations.status = 'accepted'
                AND invitations.accepted_at IS NOT NULL
            ) INTO matching_proposal;
          ELSIF NEW.assigned_by_type = 'owner_governance' THEN
            SELECT EXISTS (
              SELECT 1 FROM public.owner_assignment_proposals AS proposals
              JOIN public.owner_invitations AS invitations
                ON invitations.owner_assignment_proposal_id = proposals.id
              WHERE proposals.id = NEW.assigned_by_id
                AND proposals.brand_id = NEW.brand_id
                AND proposals.target_owner_identity_id = NEW.owner_identity_id
                AND proposals.action = 'add'
                AND proposals.status IN ('executed', 'approved')
                AND invitations.status = 'accepted'
                AND invitations.accepted_at IS NOT NULL
            ) INTO matching_proposal;
          ELSE
            matching_proposal := NEW.assigned_by_type = 'system_migration';
          END IF;
          IF NOT matching_proposal THEN
            RAISE EXCEPTION USING ERRCODE = '23514',
              MESSAGE = 'Owner Assignment requires accepted invitation or migration evidence';
          END IF;
          RETURN NEW;
        END IF;

        IF (NEW.owner_identity_id, NEW.brand_id, NEW.assigned_at, NEW.assigned_by_type,
            NEW.assigned_by_id) IS DISTINCT FROM
           (OLD.owner_identity_id, OLD.brand_id, OLD.assigned_at, OLD.assigned_by_type,
            OLD.assigned_by_id) THEN
          RAISE EXCEPTION USING ERRCODE = '23514',
            MESSAGE = 'Owner Assignment identity and provenance are immutable';
        END IF;

        IF OLD.status = 'active' AND NEW.status = 'suspended' THEN
          SELECT EXISTS (
            SELECT 1 FROM public.owner_assignment_proposals AS proposals
            WHERE proposals.id = NEW.suspension_proposal_id
              AND proposals.target_assignment_id = OLD.id
              AND proposals.brand_id = OLD.brand_id
              AND proposals.action IN ('suspend', 'emergency_suspend')
              AND proposals.status IN ('pending', 'awaiting_root', 'scheduled', 'under_review')
          ) INTO matching_proposal;
        ELSIF OLD.status = 'suspended' AND NEW.status = 'active' THEN
          SELECT EXISTS (
            SELECT 1 FROM public.owner_assignment_proposals AS proposals
            WHERE proposals.target_assignment_id = OLD.id
              AND proposals.brand_id = OLD.brand_id
              AND (
                (proposals.action = 'restore'
                  AND proposals.status IN ('pending', 'awaiting_root', 'scheduled'))
                OR
                (proposals.id = OLD.suspension_proposal_id
                  AND proposals.action = 'emergency_suspend'
                  AND proposals.status = 'under_review')
              )
          ) INTO matching_proposal;
        ELSIF OLD.status IN ('active', 'suspended') AND NEW.status = 'ended' THEN
          SELECT EXISTS (
            SELECT 1 FROM public.owner_assignment_proposals AS proposals
            WHERE proposals.target_assignment_id = OLD.id
              AND proposals.brand_id = OLD.brand_id
              AND proposals.action IN ('depart', 'remove')
              AND proposals.status IN ('pending', 'awaiting_root', 'scheduled')
          ) INTO matching_proposal;
        ELSE
          matching_proposal := NEW.status = OLD.status;
        END IF;
        IF NOT matching_proposal THEN
          RAISE EXCEPTION USING ERRCODE = '23514',
            MESSAGE = 'Owner Assignment transition lacks active governance evidence';
        END IF;

        IF OLD.status = 'active' AND NEW.status <> 'active' THEN
          PERFORM 1 FROM public.brands WHERE id = OLD.brand_id FOR UPDATE;
          SELECT count(*) INTO other_active
          FROM public.owner_brand_assignments
          WHERE brand_id = OLD.brand_id AND id <> OLD.id AND status = 'active';
          IF other_active = 0 THEN
            RAISE EXCEPTION USING ERRCODE = '23514',
              MESSAGE = 'A Brand must retain a final active Owner';
          END IF;
        END IF;
        RETURN NEW;
      END
      $function$;

      CREATE TRIGGER owner_brand_assignments_protect_governance
      BEFORE INSERT OR UPDATE OR DELETE ON public.owner_brand_assignments
      FOR EACH ROW EXECUTE FUNCTION public.identity_protect_current_owner_assignment();

      CREATE FUNCTION public.identity_record_owner_assignment_evidence() RETURNS trigger
      LANGUAGE plpgsql
      SECURITY DEFINER
      SET search_path TO pg_catalog, public
      AS $function$
      DECLARE
        evidence_invitation_id uuid;
      BEGIN
        IF NEW.assigned_by_type = 'platform_root' THEN
          SELECT invitations.id INTO evidence_invitation_id
          FROM public.owner_invitations AS invitations
          WHERE invitations.brand_id = NEW.brand_id
            AND invitations.owner_identity_id = NEW.owner_identity_id
            AND invitations.invited_by_type = 'platform_root'
            AND invitations.invited_by_id = NEW.assigned_by_id
            AND invitations.status = 'accepted'
          ORDER BY invitations.accepted_at DESC, invitations.id
          LIMIT 1;
        ELSIF NEW.assigned_by_type = 'owner_governance' THEN
          SELECT invitations.id INTO evidence_invitation_id
          FROM public.owner_invitations AS invitations
          WHERE invitations.owner_assignment_proposal_id = NEW.assigned_by_id
            AND invitations.brand_id = NEW.brand_id
            AND invitations.owner_identity_id = NEW.owner_identity_id
            AND invitations.status = 'accepted'
          ORDER BY invitations.accepted_at DESC, invitations.id
          LIMIT 1;
        END IF;

        INSERT INTO public.owner_assignment_history (
          id, brand_id, owner_identity_id, owner_invitation_id, status, generation,
          effective_from, governance_policy_version, transition_actor_type,
          transition_actor_id, lock_version, created_at, updated_at, suspended_at
        ) VALUES (
          NEW.id, NEW.brand_id, NEW.owner_identity_id, evidence_invitation_id,
          NEW.status, 1, NEW.assigned_at,
          CASE NEW.assigned_by_type
            WHEN 'system_migration' THEN 'system-migration-v1'
            ELSE 'qualified-majority-v2'
          END,
          CASE NEW.assigned_by_type
            WHEN 'platform_root' THEN 'platform_root'
            WHEN 'owner_governance' THEN 'brand_owner'
            ELSE 'system'
          END,
          NEW.assigned_by_id, 0, NEW.created_at, NEW.updated_at, NEW.suspended_at
        ) ON CONFLICT (id) DO NOTHING;
        RETURN NEW;
      END
      $function$;

      CREATE TRIGGER owner_brand_assignments_retain_evidence
      AFTER INSERT ON public.owner_brand_assignments
      FOR EACH ROW EXECUTE FUNCTION public.identity_record_owner_assignment_evidence();
    SQL
  end

  def remove_organization_root
    execute "DROP TABLE public.organizations CASCADE"
  end

  def rename_audit_evidence_tables
    rename_table :organization_audit_event_catalog, :brand_audit_event_catalog
    rename_table :organization_audit_events, :brand_audit_events

    if column_exists?(:payment_settlement_transition_contexts, :organization_audit_event_id)
      rename_column :payment_settlement_transition_contexts,
        :organization_audit_event_id, :brand_audit_event_id
    end
  end

  def normalize_schema_object_names
    normalize_constraint_names
    normalize_index_names
  end

  def normalize_constraint_names
    constraints = select_all(<<~SQL)
      SELECT
        constraints.conrelid::regclass::text AS table_name,
        constraints.conname AS name
      FROM pg_constraint AS constraints
      JOIN pg_namespace AS namespaces ON namespaces.oid = constraints.connamespace
      WHERE namespaces.nspname = 'public'
        AND (
          constraints.conname ILIKE '%organization%'
          OR constraints.conname ILIKE '%owner_membership%'
        )
      ORDER BY constraints.conrelid, constraints.conname
    SQL

    constraints.each_with_index do |constraint, index|
      old_name = constraint.fetch("name")
      new_name = available_object_name(
        clean_legacy_name(old_name), suffix: "constraint_#{index}", kind: :constraint
      )
      execute <<~SQL
        ALTER TABLE #{constraint.fetch('table_name')}
        RENAME CONSTRAINT #{quote_column_name(old_name)} TO #{quote_column_name(new_name)}
      SQL
    end
  end

  def normalize_index_names
    indexes = select_all(<<~SQL)
      SELECT indexes.relname AS name
      FROM pg_class AS indexes
      JOIN pg_namespace AS namespaces ON namespaces.oid = indexes.relnamespace
      LEFT JOIN pg_constraint AS constraints ON constraints.conindid = indexes.oid
      WHERE namespaces.nspname = 'public'
        AND indexes.relkind = 'i'
        AND (
          indexes.relname ILIKE '%organization%'
          OR indexes.relname ILIKE '%owner_membership%'
        )
      ORDER BY indexes.relname
    SQL

    indexes.each_with_index do |index_record, index|
      old_name = index_record.fetch("name")
      new_name = available_object_name(
        clean_legacy_name(old_name), suffix: "index_#{index}", kind: :index
      )
      execute <<~SQL
        ALTER INDEX #{quote_table_name(old_name)} RENAME TO #{quote_column_name(new_name)}
      SQL
    end
  end

  def establish_brand_and_branch_integrity
    execute <<~SQL
      CREATE UNIQUE INDEX IF NOT EXISTS uq_branches_id_brand
      ON public.branches (id, brand_id)
    SQL

    brand_tables = select_values(<<~SQL)
      SELECT columns.table_name
      FROM information_schema.columns AS columns
      WHERE columns.table_schema = 'public'
        AND columns.column_name = 'brand_id'
        AND columns.table_name <> 'brands'
      ORDER BY columns.table_name
    SQL

    brand_tables.each do |table|
      next if foreign_key_exists_for_columns?(table, [ "brand_id" ], "brands")

      constraint_name = shortened_name("fk_#{table}_brand")
      execute <<~SQL
        ALTER TABLE #{quote_table_name(table)}
        ADD CONSTRAINT #{quote_column_name(constraint_name)}
        FOREIGN KEY (brand_id) REFERENCES public.brands(id) ON DELETE RESTRICT
      SQL
    end

    branch_tables = select_values(<<~SQL)
      SELECT branch_columns.table_name
      FROM information_schema.columns AS branch_columns
      JOIN information_schema.columns AS brand_columns
        ON brand_columns.table_schema = branch_columns.table_schema
        AND brand_columns.table_name = branch_columns.table_name
        AND brand_columns.column_name = 'brand_id'
      WHERE branch_columns.table_schema = 'public'
        AND branch_columns.column_name = 'branch_id'
        AND branch_columns.table_name <> 'branches'
      ORDER BY branch_columns.table_name
    SQL

    branch_tables.each do |table|
      next if foreign_key_exists_for_columns?(table, %w[branch_id brand_id], "branches")

      constraint_name = shortened_name("fk_#{table}_branch_brand")
      execute <<~SQL
        ALTER TABLE #{quote_table_name(table)}
        ADD CONSTRAINT #{quote_column_name(constraint_name)}
        FOREIGN KEY (branch_id, brand_id)
        REFERENCES public.branches(id, brand_id) ON DELETE RESTRICT
      SQL
    end
  end

  def restore_affected_functions(functions)
    pending = functions.reject do |function|
      OBSOLETE_FUNCTIONS.include?(function.fetch("name"))
    end
    last_failures = {}

    until pending.empty?
      restored = []

      pending.each do |function|
        connection.transaction(requires_new: true) do
          execute brand_rooted_sql(function.fetch("definition"))
        end
        restored << function
        last_failures.delete(function.fetch("name"))
      rescue ActiveRecord::StatementInvalid => error
        last_failures[function.fetch("name")] = error
      end

      if restored.empty?
        details = last_failures.map do |name, error|
          "#{name}: #{error.cause&.message || error.message}"
        end.join("\n")
        raise ActiveRecord::StatementInvalid,
          "Unable to recreate Brand-rooted database functions:\n#{details}"
      end

      pending -= restored
    end
  end

  def restore_affected_triggers(triggers)
    triggers.each do |trigger|
      next if OBSOLETE_FUNCTIONS.include?(trigger.fetch("function_name"))

      execute brand_rooted_sql(trigger.fetch("definition"))
    end
  end

  def brand_rooted_sql(definition)
    sql = definition.dup

    if sql.include?("catalog_guard_runtime_mutation")
      sql.gsub!("  row_organization uuid;\n", "")
      sql.gsub!(/  row_organization := CASE\n.*?  END;\n/m, "")
      sql.gsub!(
        "  IF row_organization IS DISTINCT FROM context_record.organization_id\n" \
          "    OR row_brand IS DISTINCT FROM context_record.brand_id",
        "  IF row_brand IS DISTINCT FROM context_record.brand_id"
      )
    end

    if sql.include?("catalog_open_runtime_mutation")
      sql.gsub!("p_organization_id uuid, p_brand_id uuid", "p_brand_id uuid")
      sql.gsub!("organization_id = p_organization_id\n      AND brand_id = p_brand_id",
        "brand_id = p_brand_id")
      sql.gsub!("WHERE id = p_brand_id AND organization_id = p_organization_id",
        "WHERE id = p_brand_id")
      sql.gsub!("organization_id, brand_id, branch_id", "brand_id, branch_id")
      sql.gsub!("p_organization_id, p_brand_id, p_branch_id", "p_brand_id, p_branch_id")
    end

    if sql.include?("identity_authenticate_brand_session") ||
        sql.include?("identity_validate_brand_session")
      sql.gsub!(
        "RETURNS TABLE(user_id uuid, organization_id uuid, brand_id uuid, branch_id uuid",
        "RETURNS TABLE(user_id uuid, brand_id uuid, branch_id uuid"
      )
      sql.gsub!(
        "    v_user.id,\n    v_branch.organization_id,\n    v_user.brand_id,",
        "    v_user.id,\n    v_user.brand_id,"
      )
    end

    sql = sql
      .gsub("ORGANIZATION", "BRAND")
      .gsub("Organization", "Brand")
      .gsub("organization", "brand")
      .gsub("OWNER_MEMBERSHIP", "OWNER_ASSIGNMENT")
      .gsub("OwnerMembership", "OwnerAssignment")
      .gsub("owner_membership", "owner_assignment")

    sql
      .gsub("brands.brand_id", "brands.id")
      .gsub("NEW.brand_id, NEW.brand_id", "NEW.brand_id")
      .gsub("OLD.brand_id, OLD.brand_id", "OLD.brand_id")
  end

  def foreign_key_exists_for_columns?(table, columns, referenced_table)
    quoted_columns = columns.map { |column| quote(column) }.join(", ")
    select_value(<<~SQL).present?
      SELECT 1
      FROM pg_constraint AS constraints
      WHERE constraints.contype = 'f'
        AND constraints.conrelid = #{quote(table)}::regclass
        AND constraints.confrelid = #{quote(referenced_table)}::regclass
        AND ARRAY(
          SELECT attributes.attname
          FROM unnest(constraints.conkey) WITH ORDINALITY AS keys(attnum, position)
          JOIN pg_attribute AS attributes
            ON attributes.attrelid = constraints.conrelid
            AND attributes.attnum = keys.attnum
          ORDER BY keys.position
        ) = ARRAY[#{quoted_columns}]::name[]
      LIMIT 1
    SQL
  end

  def clean_legacy_name(name)
    name
      .gsub("organization", "brand")
      .gsub("owner_membership", "owner_assignment")
  end

  def available_object_name(preferred, suffix:, kind:)
    candidate = shortened_name(preferred)
    return candidate unless schema_object_exists?(candidate, kind: kind)

    shortened_name("#{preferred}_#{suffix}")
  end

  def schema_object_exists?(name, kind:)
    case kind
    when :constraint
      select_value(<<~SQL).present?
        SELECT 1 FROM pg_constraint
        WHERE connamespace = 'public'::regnamespace AND conname = #{quote(name)}
        LIMIT 1
      SQL
    when :index
      select_value(<<~SQL).present?
        SELECT 1 FROM pg_class
        WHERE relnamespace = 'public'::regnamespace AND relkind = 'i'
          AND relname = #{quote(name)}
        LIMIT 1
      SQL
    end
  end

  def shortened_name(name)
    return name if name.bytesize <= 63

    digest = Digest::SHA256.hexdigest(name).first(10)
    "#{name.byteslice(0, 52)}_#{digest}"
  end
end
