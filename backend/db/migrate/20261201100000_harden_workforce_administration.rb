class HardenWorkforceAdministration < ActiveRecord::Migration[8.1]
  def up
    add_index :employee_branch_assignments, :owner_approval_reference,
      unique: true,
      name: "uq_employee_branch_assignments_owner_approval"
    add_index :employee_branch_assignments, :termination_approval_reference,
      unique: true,
      where: "termination_approval_reference IS NOT NULL",
      name: "uq_employee_branch_assignments_termination_approval"

    execute <<~SQL
      CREATE FUNCTION public.workforce_reject_history_truncate()
      RETURNS trigger
      LANGUAGE plpgsql
      SECURITY INVOKER
      SET search_path = pg_catalog, public
      AS $function$
      BEGIN
        RAISE EXCEPTION USING ERRCODE = 'P2A04',
          MESSAGE = 'Workforce history cannot be truncated';
      END
      $function$;

      CREATE TRIGGER employee_branch_assignments_reject_truncate
      BEFORE TRUNCATE ON public.employee_branch_assignments
      FOR EACH STATEMENT EXECUTE FUNCTION public.workforce_reject_history_truncate();

      CREATE TRIGGER employees_reject_truncate
      BEFORE TRUNCATE ON public.employees
      FOR EACH STATEMENT EXECUTE FUNCTION public.workforce_reject_history_truncate();
    SQL
  end

  def down
    execute "DROP TRIGGER IF EXISTS employees_reject_truncate ON public.employees"
    execute "DROP TRIGGER IF EXISTS employee_branch_assignments_reject_truncate ON public.employee_branch_assignments"
    execute "DROP FUNCTION IF EXISTS public.workforce_reject_history_truncate()"
    remove_index :employee_branch_assignments, name: "uq_employee_branch_assignments_termination_approval"
    remove_index :employee_branch_assignments, name: "uq_employee_branch_assignments_owner_approval"
  end
end
