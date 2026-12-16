class ContractWorkforceAuthority < ActiveRecord::Migration[8.1]
  FUNCTION_NAMES = %w[
    catalog_lock_runtime_authorization
    catalog_open_runtime_mutation
    catalog_runtime_authorization_is_current
    enforce_cash_refund_custody
    identity_business_webauthn_authenticated_context
    identity_business_webauthn_authentication_context
    identity_business_webauthn_complete
    identity_business_webauthn_create_ceremony
    order_open_commercial_transition
    payment_financial_authority_is_current
    payment_refund_authority_is_current
    payment_review_authority_is_current
    preparation_open_execution_transition
    reporting_daily_close_authority_is_current
  ].freeze

  def up
    # Owner-shaped rows are historical evidence for the authority model being retired. They are
    # deliberately retained until the Permission Profile contraction archives the complete source
    # tables and records their fail-closed reconciliation outcome.
    normalize_operational_authority_constraints
    normalize_operational_authority_functions
  end

  def down
    raise ActiveRecord::IrreversibleMigration,
      "the duplicate workforce Owner authority is intentionally removed"
  end

  private

  def replace_check_constraint(table, name, expression)
    execute <<~SQL
      ALTER TABLE #{quote_table_name(table)}
        DROP CONSTRAINT IF EXISTS #{quote_column_name(name)};
      ALTER TABLE #{quote_table_name(table)}
        ADD CONSTRAINT #{quote_column_name(name)} CHECK (#{expression});
    SQL
  end

  def normalize_operational_authority_constraints
    execute <<~SQL
      DO $contract$
      DECLARE
        constraint_record record;
        definition text;
      BEGIN
        FOR constraint_record IN
          SELECT constraint_definition.oid,
                 constraint_definition.conname,
                 constraint_definition.conrelid::regclass AS relation_name,
                 pg_get_constraintdef(constraint_definition.oid) AS definition
          FROM pg_constraint AS constraint_definition
          JOIN pg_namespace AS namespace
            ON namespace.oid = constraint_definition.connamespace
          WHERE namespace.nspname = 'public'
            AND constraint_definition.contype = 'c'
            AND pg_get_constraintdef(constraint_definition.oid) LIKE '%authority_kind%owner%'
        LOOP
          definition := replace(
            constraint_record.definition,
            '''owner''::character varying, ',
            ''
          );
          definition := replace(definition, '''owner''::text, ', '');
          EXECUTE format(
            'ALTER TABLE %s DROP CONSTRAINT %I',
            constraint_record.relation_name,
            constraint_record.conname
          );
          EXECUTE format(
            'ALTER TABLE %s ADD CONSTRAINT %I %s',
            constraint_record.relation_name,
            constraint_record.conname,
            definition
          );
        END LOOP;
      END
      $contract$;
    SQL
  end

  def normalize_operational_authority_functions
    names = FUNCTION_NAMES.map { |name| connection.quote(name) }.join(", ")
    execute <<~SQL
      DO $contract$
      DECLARE
        function_record record;
        definition text;
      BEGIN
        FOR function_record IN
          SELECT procedure_definition.oid,
                 procedure_definition.proname,
                 pg_get_functiondef(procedure_definition.oid) AS definition
          FROM pg_proc AS procedure_definition
          JOIN pg_namespace AS namespace
            ON namespace.oid = procedure_definition.pronamespace
          WHERE namespace.nspname = 'public'
            AND procedure_definition.prokind = 'f'
            AND procedure_definition.proname IN (#{names})
        LOOP
          definition := replace(function_record.definition, '''owner''', '''branch_manager''');
          definition := replace(definition, 'Owner authority', 'Workforce authority');
          definition := replace(definition, 'Brand Owner role', 'Branch workforce role');

          definition := replace(
            definition,
            'CASE WHEN v_role_code = ''branch_manager'' THEN NULL::uuid ELSE p_branch_id END',
            'p_branch_id'
          );
          definition := replace(
            definition,
            'v_branch_scope := CASE WHEN v_role_code = ''branch_manager'' THEN NULL::uuid ELSE v_ceremony.branch_id END;',
            'v_branch_scope := v_ceremony.branch_id;'
          );
          definition := replace(
            definition,
            'CASE WHEN p_authority_kind = ''branch_manager'' THEN NULL ELSE p_branch_id END',
            'p_branch_id'
          );
          definition := replace(
            definition,
            'IF (p_authority_kind = ''branch_manager'' AND (v_role.brand_id IS NOT NULL OR v_role.branch_id IS NOT NULL))\n    OR (p_authority_kind <> ''branch_manager'' AND v_role.branch_id IS DISTINCT FROM p_branch_id) THEN',
            'IF v_role.branch_id IS DISTINCT FROM p_branch_id THEN'
          );
          definition := replace(
            definition,
            'IF p_authority_kind = ''branch_manager'' THEN\n    RETURN p_employee_reference IS NULL;\n  END IF;',
            ''
          );

          IF function_record.proname = 'catalog_lock_runtime_authorization' THEN
            definition := replace(
              definition,
              'roles.brand_id IS NULL AND roles.branch_id IS NULL',
              'roles.brand_id = context_record.brand_id AND roles.branch_id = context_record.branch_id'
            );
            definition := replace(
              definition,
              'assurances.branch_id IS NULL',
              'assurances.branch_id = context_record.branch_id'
            );
          ELSIF function_record.proname = 'catalog_runtime_authorization_is_current' THEN
            definition := replace(
              definition,
              'roles.brand_id IS NULL AND roles.branch_id IS NULL',
              'roles.brand_id = contexts.brand_id AND roles.branch_id = contexts.branch_id'
            );
            definition := replace(
              definition,
              'assurances.branch_id IS NULL',
              'assurances.branch_id = contexts.branch_id'
            );
          ELSIF function_record.proname = 'catalog_open_runtime_mutation' THEN
            definition := replace(
              definition,
              'role_code = ''branch_manager'' AND brand_id IS NULL AND branch_id IS NULL',
              'role_code = ''branch_manager'' AND brand_id = p_brand_id AND branch_id = p_branch_id'
            );
            definition := replace(
              definition,
              'branch_id IS NULL',
              'branch_id = p_branch_id'
            );
          END IF;

          EXECUTE definition;
        END LOOP;
      END
      $contract$;
    SQL
  end
end
