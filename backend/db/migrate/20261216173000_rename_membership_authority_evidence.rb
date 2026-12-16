class RenameMembershipAuthorityEvidence < ActiveRecord::Migration[8.1]
  def up
    definitions = membership_evidence_function_definitions
    rename_evidence_columns
    replace_evidence_functions(definitions)
    rename_evidence_constraints
    rename_audit_catalog_keys
  end

  def down
    raise ActiveRecord::IrreversibleMigration,
      "workforce membership evidence replaces legacy role-assignment terminology"
  end

  private

  def membership_evidence_function_definitions
    connection.exec_query(<<~SQL).map do |row|
      SELECT procedures.oid::regprocedure::text AS signature,
             pg_get_functiondef(procedures.oid) AS definition,
             EXISTS (
               SELECT 1 FROM pg_depend AS dependencies
               WHERE dependencies.refobjid = procedures.oid
                 AND dependencies.deptype = 'n'
             ) AS has_dependents
      FROM pg_proc AS procedures
      JOIN pg_namespace AS namespaces
        ON namespaces.oid = procedures.pronamespace
      WHERE namespaces.nspname = 'public'
        AND procedures.prokind = 'f'
        AND pg_get_functiondef(procedures.oid) LIKE '%role_assignment_reference%'
      ORDER BY procedures.oid
    SQL
      {
        signature: row.fetch("signature"),
        definition: row.fetch("definition"),
        has_dependents: ActiveModel::Type::Boolean.new.cast(row.fetch("has_dependents"))
      }
    end
  end

  def rename_evidence_columns
    connection.exec_query(<<~SQL).each do |row|
      SELECT table_name
      FROM information_schema.columns
      WHERE table_schema = 'public'
        AND column_name = 'role_assignment_reference'
      ORDER BY table_name
    SQL
      rename_column row.fetch("table_name"),
        :role_assignment_reference, :membership_reference
    end
  end

  def replace_evidence_functions(definitions)
    definitions.reject { |definition| definition.fetch(:has_dependents) }.each do |definition|
      execute "DROP FUNCTION #{definition.fetch(:signature)}"
    end

    definitions.each do |definition|
      execute definition.fetch(:definition).gsub(
        "role_assignment_reference",
        "membership_reference"
      )
    end
  end

  def rename_evidence_constraints
    execute <<~SQL
      DO $rename$
      DECLARE
        constraint_record record;
        replacement_name text;
      BEGIN
        FOR constraint_record IN
          SELECT constraints.conrelid::regclass AS relation_name,
                 constraints.conname
          FROM pg_constraint AS constraints
          JOIN pg_namespace AS namespaces
            ON namespaces.oid = constraints.connamespace
          WHERE namespaces.nspname = 'public'
            AND constraints.conname LIKE '%role_assignment_reference%'
        LOOP
          replacement_name := replace(
            constraint_record.conname,
            'role_assignment_reference',
            'membership_reference'
          );
          EXECUTE format(
            'ALTER TABLE %s RENAME CONSTRAINT %I TO %I',
            constraint_record.relation_name,
            constraint_record.conname,
            replacement_name
          );
        END LOOP;
      END
      $rename$;
    SQL
  end

  def rename_audit_catalog_keys
    execute "ALTER TABLE public.brand_audit_event_catalog DISABLE TRIGGER USER"

    execute <<~SQL
      UPDATE public.brand_audit_event_catalog
      SET allowed_metadata_keys = array_replace(
            allowed_metadata_keys,
            'role_assignment_reference'::varchar,
            'membership_reference'::varchar
          ),
          required_metadata_keys = array_replace(
            required_metadata_keys,
            'role_assignment_reference'::varchar,
            'membership_reference'::varchar
          )
      WHERE 'role_assignment_reference' = ANY(allowed_metadata_keys)
         OR 'role_assignment_reference' = ANY(required_metadata_keys);
    SQL

    execute "ALTER TABLE public.brand_audit_event_catalog ENABLE TRIGGER USER"
  end
end
