class RestoreWorkforceBrandScheduleConstraints < ActiveRecord::Migration[8.1]
  def up
    execute <<~SQL
      ALTER TABLE public.employee_branch_assignments
        ADD CONSTRAINT employee_branch_assignments_no_overlapping_primary
        EXCLUDE USING gist (
          brand_id public.gist_uuid_ops WITH =,
          employee_id public.gist_uuid_ops WITH =,
          tstzrange(effective_from, COALESCE(terminated_at, effective_until), '[)') WITH &&
        ) WHERE (assignment_kind = 'primary' AND superseded_by_assignment_id IS NULL)
        DEFERRABLE INITIALLY DEFERRED;

      ALTER TABLE public.employee_branch_assignments
        ADD CONSTRAINT employee_branch_assignments_no_overlapping_employee_branch
        EXCLUDE USING gist (
          brand_id public.gist_uuid_ops WITH =,
          employee_id public.gist_uuid_ops WITH =,
          branch_id public.gist_uuid_ops WITH =,
          tstzrange(effective_from, COALESCE(terminated_at, effective_until), '[)') WITH &&
        ) WHERE (superseded_by_assignment_id IS NULL)
        DEFERRABLE INITIALLY DEFERRED;
    SQL
  end

  def down
    raise ActiveRecord::IrreversibleMigration,
      "Brand-scoped Workforce schedule integrity is required by the contracted architecture"
  end
end
