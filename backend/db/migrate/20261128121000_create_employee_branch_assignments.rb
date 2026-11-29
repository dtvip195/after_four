# frozen_string_literal: true

class CreateEmployeeBranchAssignments < ActiveRecord::Migration[8.1]
  OWNERSHIP_COMMENT = "POS-2A-B2:20261128121000:MIGRATION_OWNED"
  CANDIDATE_INDEXES = {
    "public.uq_employees_id_organization" => %w[employees id organization_id],
    "public.uq_branches_id_brand" => %w[branches id brand_id],
    "public.uq_brands_id_organization" => %w[brands id organization_id]
  }.freeze

  def up
    CANDIDATE_INDEXES.each_key do |qualified_name|
      if select_value("SELECT to_regclass(#{connection.quote(qualified_name)})").present?
        raise ActiveRecord::MigrationError, "candidate index name already exists: #{qualified_name}"
      end
    end

    execute <<~SQL
      CREATE UNIQUE INDEX uq_employees_id_organization
        ON public.employees (id, organization_id);
      CREATE UNIQUE INDEX uq_branches_id_brand
        ON public.branches (id, brand_id);
      CREATE UNIQUE INDEX uq_brands_id_organization
        ON public.brands (id, organization_id);

      COMMENT ON INDEX public.uq_employees_id_organization
        IS 'POS-2A-B2:20261128121000:MIGRATION_OWNED';
      COMMENT ON INDEX public.uq_branches_id_brand
        IS 'POS-2A-B2:20261128121000:MIGRATION_OWNED';
      COMMENT ON INDEX public.uq_brands_id_organization
        IS 'POS-2A-B2:20261128121000:MIGRATION_OWNED';

      CREATE TABLE public.employee_branch_assignments (
        id uuid DEFAULT gen_random_uuid() NOT NULL,
        organization_id uuid NOT NULL,
        brand_id uuid NOT NULL,
        employee_id uuid NOT NULL,
        branch_id uuid NOT NULL,
        assignment_kind character varying(20) NOT NULL,
        effective_from timestamp(6) with time zone NOT NULL,
        effective_until timestamp(6) with time zone,
        terminated_at timestamp(6) with time zone,
        reason text NOT NULL,
        owner_approval_reference uuid NOT NULL,
        approved_by_actor_reference uuid NOT NULL,
        termination_approval_reference uuid,
        ended_by_actor_reference uuid,
        supersession_generation integer DEFAULT 0 NOT NULL,
        superseded_by_assignment_id uuid,
        superseded_at timestamp(6) with time zone,
        lock_version integer DEFAULT 0 NOT NULL,
        created_at timestamp(6) with time zone NOT NULL,
        updated_at timestamp(6) with time zone NOT NULL,

        CONSTRAINT employee_branch_assignments_pkey PRIMARY KEY (id),
        CONSTRAINT employee_branch_assignments_kind_check
          CHECK (assignment_kind IN ('primary', 'temporary')),
        CONSTRAINT employee_branch_assignments_effective_interval_valid
          CHECK (effective_until IS NULL OR effective_until > effective_from),
        CONSTRAINT employee_branch_assignments_temporary_end_required
          CHECK (assignment_kind <> 'temporary' OR effective_until IS NOT NULL),
        CONSTRAINT employee_branch_assignments_temporary_duration_bounded
          CHECK (assignment_kind <> 'temporary' OR
                 effective_until <= effective_from + interval '2160 hours'),
        CONSTRAINT employee_branch_assignments_reason_nonblank
          CHECK (reason <> '' AND reason !~ '^[[:space:]]*$'),
        CONSTRAINT employee_branch_assignments_lock_version_nonnegative
          CHECK (lock_version >= 0),
        CONSTRAINT employee_branch_assignments_generation_nonnegative
          CHECK (supersession_generation >= 0),
        CONSTRAINT employee_branch_assignments_supersession_pair
          CHECK ((superseded_by_assignment_id IS NULL) = (superseded_at IS NULL)),
        CONSTRAINT employee_branch_assignments_not_self_superseded
          CHECK (superseded_by_assignment_id IS NULL OR superseded_by_assignment_id <> id),
        CONSTRAINT employee_branch_assignments_termination_triplet
          CHECK ((terminated_at IS NULL) = (termination_approval_reference IS NULL)
             AND (terminated_at IS NULL) = (ended_by_actor_reference IS NULL)),
        CONSTRAINT employee_branch_assignments_termination_after_start
          CHECK (terminated_at IS NULL OR terminated_at >= effective_from),
        CONSTRAINT employee_branch_assignments_termination_before_schedule_end
          CHECK (terminated_at IS NULL OR effective_until IS NULL OR terminated_at < effective_until),
        CONSTRAINT employee_branch_assignments_updated_at_not_before_created_at
          CHECK (updated_at >= created_at),
        CONSTRAINT employee_branch_assignments_termination_not_after_recording
          CHECK (terminated_at IS NULL OR terminated_at <= updated_at),
        CONSTRAINT employee_branch_assignments_supersession_recorded_at_update
          CHECK (superseded_at IS NULL OR superseded_at = updated_at),
        CONSTRAINT employee_branch_assignments_owner_approval_reference_nonzero
          CHECK (owner_approval_reference <> '00000000-0000-0000-0000-000000000000'::uuid),
        CONSTRAINT employee_branch_assignments_approved_by_actor_reference_nonzero
          CHECK (approved_by_actor_reference <> '00000000-0000-0000-0000-000000000000'::uuid),
        CONSTRAINT employee_branch_assignments_termination_approval_ref_nonzero
          CHECK (termination_approval_reference IS NULL OR
                 termination_approval_reference <> '00000000-0000-0000-0000-000000000000'::uuid),
        CONSTRAINT employee_branch_assignments_ended_by_actor_reference_nonzero
          CHECK (ended_by_actor_reference IS NULL OR
                 ended_by_actor_reference <> '00000000-0000-0000-0000-000000000000'::uuid),

        CONSTRAINT fk_employee_branch_assignments_organization
          FOREIGN KEY (organization_id) REFERENCES public.organizations(id)
          ON UPDATE RESTRICT ON DELETE RESTRICT,
        CONSTRAINT fk_employee_branch_assignments_employee_organization
          FOREIGN KEY (employee_id, organization_id)
          REFERENCES public.employees(id, organization_id)
          ON UPDATE RESTRICT ON DELETE RESTRICT,
        CONSTRAINT fk_employee_branch_assignments_branch_brand
          FOREIGN KEY (branch_id, brand_id)
          REFERENCES public.branches(id, brand_id)
          ON UPDATE RESTRICT ON DELETE RESTRICT,
        CONSTRAINT fk_employee_branch_assignments_brand_organization
          FOREIGN KEY (brand_id, organization_id)
          REFERENCES public.brands(id, organization_id)
          ON UPDATE RESTRICT ON DELETE RESTRICT
      );

      -- These restrictive composite FKs intentionally preserve the scope captured
      -- by immutable assignment history. A referenced Employee/Branch/Brand scope
      -- key cannot be reparented in place while a historical assignment remains.
      CREATE UNIQUE INDEX uq_employee_branch_assignments_id_organization_employee
        ON public.employee_branch_assignments (id, organization_id, employee_id);
      CREATE UNIQUE INDEX uq_employee_branch_assignments_successor_target
        ON public.employee_branch_assignments (superseded_by_assignment_id)
        WHERE superseded_by_assignment_id IS NOT NULL;
      CREATE INDEX ix_employee_branch_assignments_scope_time
        ON public.employee_branch_assignments
        (organization_id, employee_id, branch_id, effective_from);
      CREATE INDEX ix_employee_branch_assignments_branch_time
        ON public.employee_branch_assignments
        (organization_id, branch_id, effective_from);

      ALTER TABLE public.employee_branch_assignments
        ADD CONSTRAINT fk_employee_branch_assignments_successor
        FOREIGN KEY (superseded_by_assignment_id, organization_id, employee_id)
        REFERENCES public.employee_branch_assignments (id, organization_id, employee_id)
        ON UPDATE RESTRICT ON DELETE RESTRICT DEFERRABLE INITIALLY DEFERRED;

      ALTER TABLE public.employee_branch_assignments
        ADD CONSTRAINT employee_branch_assignments_no_overlapping_primary
        EXCLUDE USING gist (
          organization_id public.gist_uuid_ops WITH =,
          employee_id public.gist_uuid_ops WITH =,
          tstzrange(effective_from, COALESCE(terminated_at, effective_until), '[)') WITH &&
        ) WHERE (assignment_kind = 'primary' AND superseded_by_assignment_id IS NULL)
        DEFERRABLE INITIALLY DEFERRED;

      ALTER TABLE public.employee_branch_assignments
        ADD CONSTRAINT employee_branch_assignments_no_overlapping_employee_branch
        EXCLUDE USING gist (
          organization_id public.gist_uuid_ops WITH =,
          employee_id public.gist_uuid_ops WITH =,
          branch_id public.gist_uuid_ops WITH =,
          tstzrange(effective_from, COALESCE(terminated_at, effective_until), '[)') WITH &&
        ) WHERE (superseded_by_assignment_id IS NULL)
        DEFERRABLE INITIALLY DEFERRED;
    SQL

    execute <<~SQL
      CREATE FUNCTION public.workforce_protect_employee_branch_assignment()
      RETURNS trigger
      LANGUAGE plpgsql
      SECURITY INVOKER
      SET search_path = pg_catalog, public
      AS $function$
      DECLARE
        termination_changed boolean;
        supersession_changed boolean;
        incoming_count integer;
        predecessor_generation integer;
      BEGIN
        IF TG_OP = 'INSERT' THEN
          IF NEW.terminated_at IS NOT NULL
             OR NEW.termination_approval_reference IS NOT NULL
             OR NEW.ended_by_actor_reference IS NOT NULL
             OR NEW.superseded_by_assignment_id IS NOT NULL
             OR NEW.superseded_at IS NOT NULL
             OR NEW.lock_version <> 0
             OR NEW.created_at <> NEW.updated_at THEN
            RAISE EXCEPTION USING ERRCODE = 'P2A04',
              MESSAGE = 'invalid initial employee branch assignment lifecycle';
          END IF;

          SELECT count(*), min(supersession_generation)
            INTO incoming_count, predecessor_generation
            FROM public.employee_branch_assignments
           WHERE superseded_by_assignment_id = NEW.id
             AND organization_id = NEW.organization_id
             AND employee_id = NEW.employee_id;

          IF incoming_count = 0 THEN
            IF NEW.supersession_generation <> 0 THEN
              RAISE EXCEPTION USING ERRCODE = 'P2A04',
                MESSAGE = 'root employee branch assignment generation must be zero';
            END IF;
          ELSIF incoming_count = 1 THEN
            IF predecessor_generation = 2147483647 THEN
              RAISE EXCEPTION USING ERRCODE = 'P2A02',
                MESSAGE = 'employee branch assignment generation overflow';
            END IF;
            IF NEW.supersession_generation <> predecessor_generation + 1 THEN
              RAISE EXCEPTION USING ERRCODE = 'P2A02',
                MESSAGE = 'invalid employee branch assignment successor generation';
            END IF;
          ELSE
            RAISE EXCEPTION USING ERRCODE = 'P2A03',
              MESSAGE = 'invalid employee branch assignment predecessor count';
          END IF;
          RETURN NEW;
        END IF;

        IF TG_OP = 'DELETE' THEN
          RAISE EXCEPTION USING ERRCODE = 'P2A04',
            MESSAGE = 'employee branch assignment history cannot be deleted';
        END IF;

        IF ROW(NEW.id, NEW.organization_id, NEW.brand_id, NEW.employee_id, NEW.branch_id,
               NEW.assignment_kind, NEW.effective_from, NEW.effective_until, NEW.reason,
               NEW.owner_approval_reference, NEW.approved_by_actor_reference,
               NEW.supersession_generation, NEW.created_at)
           IS DISTINCT FROM
           ROW(OLD.id, OLD.organization_id, OLD.brand_id, OLD.employee_id, OLD.branch_id,
               OLD.assignment_kind, OLD.effective_from, OLD.effective_until, OLD.reason,
               OLD.owner_approval_reference, OLD.approved_by_actor_reference,
               OLD.supersession_generation, OLD.created_at) THEN
          RAISE EXCEPTION USING ERRCODE = 'P2A04',
            MESSAGE = 'immutable employee branch assignment fact changed';
        END IF;

        termination_changed :=
          ROW(NEW.terminated_at, NEW.termination_approval_reference, NEW.ended_by_actor_reference)
          IS DISTINCT FROM
          ROW(OLD.terminated_at, OLD.termination_approval_reference, OLD.ended_by_actor_reference);
        supersession_changed := ROW(NEW.superseded_by_assignment_id, NEW.superseded_at)
          IS DISTINCT FROM ROW(OLD.superseded_by_assignment_id, OLD.superseded_at);

        IF termination_changed AND supersession_changed THEN
          RAISE EXCEPTION USING ERRCODE = 'P2A06',
            MESSAGE = 'termination and supersession cannot transition together';
        ELSIF termination_changed THEN
          IF OLD.terminated_at IS NOT NULL
             OR OLD.termination_approval_reference IS NOT NULL
             OR OLD.ended_by_actor_reference IS NOT NULL
             OR NEW.terminated_at IS NULL
             OR NEW.termination_approval_reference IS NULL
             OR NEW.ended_by_actor_reference IS NULL
             OR OLD.superseded_by_assignment_id IS NOT NULL THEN
            RAISE EXCEPTION USING ERRCODE = 'P2A05',
              MESSAGE = 'invalid employee branch assignment termination transition';
          END IF;
        ELSIF supersession_changed THEN
          IF OLD.superseded_by_assignment_id IS NOT NULL
             OR OLD.superseded_at IS NOT NULL
             OR NEW.superseded_by_assignment_id IS NULL
             OR NEW.superseded_at IS NULL THEN
            RAISE EXCEPTION USING ERRCODE = 'P2A01',
              MESSAGE = 'invalid employee branch assignment supersession transition';
          END IF;
        ELSE
          RAISE EXCEPTION USING ERRCODE = 'P2A04',
            MESSAGE = 'update changes no authorized lifecycle fact';
        END IF;

        IF NEW.lock_version <> OLD.lock_version + 1 OR NEW.updated_at <= OLD.updated_at THEN
          RAISE EXCEPTION USING ERRCODE = 'P2A04',
            MESSAGE = 'lifecycle update lacks exact lock/timestamp advance';
        END IF;
        IF supersession_changed AND NEW.superseded_at <> NEW.updated_at THEN
          RAISE EXCEPTION USING ERRCODE = 'P2A04',
            MESSAGE = 'supersession timestamp must equal update timestamp';
        END IF;
        RETURN NEW;
      END
      $function$;

      CREATE FUNCTION public.workforce_validate_assignment_supersession()
      RETURNS trigger
      LANGUAGE plpgsql
      SECURITY INVOKER
      SET search_path = pg_catalog, public
      AS $function$
      DECLARE
        subject public.employee_branch_assignments%ROWTYPE;
        successor_generation integer;
        incoming_count integer;
        predecessor_generation integer;
      BEGIN
        SELECT * INTO subject
          FROM public.employee_branch_assignments
         WHERE id = NEW.id
         FOR KEY SHARE;
        IF NOT FOUND THEN RETURN NULL; END IF;

        IF subject.superseded_by_assignment_id IS NOT NULL THEN
          SELECT supersession_generation
            INTO successor_generation
            FROM public.employee_branch_assignments
           WHERE id = subject.superseded_by_assignment_id
             AND organization_id = subject.organization_id
             AND employee_id = subject.employee_id;

          IF FOUND THEN
            IF subject.supersession_generation = 2147483647 THEN
              RAISE EXCEPTION USING ERRCODE = 'P2A02',
                MESSAGE = 'employee branch assignment generation overflow';
            END IF;
            IF successor_generation <> subject.supersession_generation + 1 THEN
              RAISE EXCEPTION USING ERRCODE = 'P2A02',
                MESSAGE = 'invalid employee branch assignment successor generation';
            END IF;
          END IF;
        END IF;

        SELECT count(*), min(supersession_generation)
          INTO incoming_count, predecessor_generation
          FROM public.employee_branch_assignments
         WHERE superseded_by_assignment_id = subject.id
           AND organization_id = subject.organization_id
           AND employee_id = subject.employee_id;

        IF incoming_count > 1 THEN
          RAISE EXCEPTION USING ERRCODE = 'P2A03',
            MESSAGE = 'invalid employee branch assignment predecessor count';
        ELSIF incoming_count = 1 THEN
          IF predecessor_generation = 2147483647 THEN
            RAISE EXCEPTION USING ERRCODE = 'P2A02',
              MESSAGE = 'employee branch assignment generation overflow';
          END IF;
          IF subject.supersession_generation <> predecessor_generation + 1 THEN
            RAISE EXCEPTION USING ERRCODE = 'P2A02',
              MESSAGE = 'invalid employee branch assignment successor generation';
          END IF;
        ELSIF subject.supersession_generation <> 0 THEN
          RAISE EXCEPTION USING ERRCODE = 'P2A03',
            MESSAGE = 'non-root employee branch assignment has no predecessor';
        END IF;
        RETURN NULL;
      END
      $function$;

      CREATE TRIGGER employee_branch_assignments_protect_history
      BEFORE INSERT OR UPDATE OR DELETE ON public.employee_branch_assignments
      FOR EACH ROW EXECUTE FUNCTION public.workforce_protect_employee_branch_assignment();

      CREATE CONSTRAINT TRIGGER employee_branch_assignments_supersession_consistent
      AFTER INSERT OR UPDATE ON public.employee_branch_assignments
      DEFERRABLE INITIALLY DEFERRED
      FOR EACH ROW EXECUTE FUNCTION public.workforce_validate_assignment_supersession();
    SQL

    CANDIDATE_INDEXES.each { |qualified_name, contract| verify_owned_candidate_index!(qualified_name, contract) }
  end

  def down
    execute "LOCK TABLE public.employee_branch_assignments IN ACCESS EXCLUSIVE MODE"
    if select_value("SELECT count(*) FROM public.employee_branch_assignments").to_i.positive?
      raise ActiveRecord::IrreversibleMigration, "employee_branch_assignments is populated"
    end

    execute "DROP TABLE public.employee_branch_assignments"
    execute "DROP FUNCTION public.workforce_validate_assignment_supersession()"
    execute "DROP FUNCTION public.workforce_protect_employee_branch_assignment()"
    CANDIDATE_INDEXES.to_a.reverse_each do |qualified_name, contract|
      drop_owned_candidate_index!(qualified_name, contract)
    end
  rescue ActiveRecord::StatementInvalid, ActiveRecord::MigrationError => error
    raise if error.is_a?(ActiveRecord::IrreversibleMigration)

    raise ActiveRecord::IrreversibleMigration,
      "POS-2A B2 rollback failed closed: #{error.message}",
      cause: error
  end

  private

  def verify_owned_candidate_index!(qualified_name, contract)
    table, *columns = contract
    row = select_one(<<~SQL)
      SELECT indexes.indisunique, indexes.indisvalid, indexes.indisready,
             pg_get_expr(indexes.indpred, indexes.indrelid) AS predicate,
             obj_description(indexes.indexrelid, 'pg_class') AS ownership_comment,
             ARRAY(
               SELECT attributes.attname
               FROM unnest(indexes.indkey) WITH ORDINALITY AS keys(attnum, position)
               JOIN pg_attribute AS attributes
                 ON attributes.attrelid = indexes.indrelid
                AND attributes.attnum = keys.attnum
               ORDER BY keys.position
             ) AS key_columns
      FROM pg_index AS indexes
      WHERE indexes.indexrelid = #{connection.quote(qualified_name)}::regclass
        AND indexes.indrelid = #{connection.quote("public.#{table}")}::regclass
    SQL
    key_columns = row&.fetch("key_columns")
    key_columns = key_columns.delete_prefix("{").delete_suffix("}").split(",") if key_columns.is_a?(String)
    valid = row && row.fetch("indisunique") && row.fetch("indisvalid") && row.fetch("indisready") &&
      row.fetch("predicate").nil? && row.fetch("ownership_comment") == OWNERSHIP_COMMENT &&
      key_columns == columns
    raise ActiveRecord::MigrationError, "candidate index verification failed: #{qualified_name}" unless valid
  end

  def drop_owned_candidate_index!(qualified_name, contract)
    verify_owned_candidate_index!(qualified_name, contract)
    dependency_count = select_value(<<~SQL).to_i
      SELECT count(*)
      FROM pg_depend
      WHERE refclassid = 'pg_class'::regclass
        AND refobjid = #{connection.quote(qualified_name)}::regclass
        AND deptype NOT IN ('i', 'a')
    SQL
    if dependency_count.positive?
      raise ActiveRecord::IrreversibleMigration,
        "candidate index still has dependencies: #{qualified_name}"
    end

    execute "DROP INDEX #{qualified_name}"
  end
end
