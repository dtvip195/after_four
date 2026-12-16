class RestoreBrandScopeIntegrity < ActiveRecord::Migration[8.1]
  def up
    restore_brand_scope_indexes
    restore_brand_scope_foreign_keys
    contract_operational_authority_constraints
    rename_residual_schema_objects
  end

  def down
    raise ActiveRecord::IrreversibleMigration,
      "Brand scope integrity and the Permission Profile authority contraction are intentional"
  end

  private

  def restore_brand_scope_indexes
    add_index :catalog_price_versions,
      %i[brand_id created_by_actor_id creation_request_id],
      unique: true,
      name: :uq_catalog_price_versions_actor_creation_request,
      if_not_exists: true

    add_index :customer_profiles,
      %i[brand_id lifecycle_status created_at],
      name: :ix_customer_profiles_directory,
      if_not_exists: true
    add_index :customer_profiles,
      %i[brand_id email_digest],
      where: "email_digest IS NOT NULL",
      name: :ix_customer_profiles_email,
      if_not_exists: true
    add_index :customer_profiles,
      %i[brand_id creation_idempotency_key],
      unique: true,
      name: :uq_customer_profiles_creation_request,
      if_not_exists: true
    add_index :customer_profiles,
      %i[brand_id phone_digest],
      unique: true,
      where: "phone_digest IS NOT NULL",
      name: :uq_customer_profiles_current_phone,
      if_not_exists: true
    add_index :customer_profiles,
      %i[id brand_id],
      unique: true,
      name: :uq_customer_profiles_id_brand,
      if_not_exists: true

    add_index :employee_branch_assignments,
      %i[brand_id branch_id effective_from],
      name: :ix_employee_branch_assignments_branch_time,
      if_not_exists: true
    add_index :employee_branch_assignments,
      %i[brand_id employee_id branch_id effective_from],
      name: :ix_employee_branch_assignments_scope_time,
      if_not_exists: true
    add_index :employee_branch_assignments,
      %i[id brand_id employee_id],
      unique: true,
      name: :uq_employee_branch_assignments_id_brand_employee,
      if_not_exists: true

    add_index :loyalty_accounts,
      %i[id brand_id],
      unique: true,
      name: :uq_loyalty_accounts_id_brand,
      if_not_exists: true
    if index_name_exists?(:loyalty_ledger_entries, :uq_loyalty_ledger_id_account_org)
      rename_index :loyalty_ledger_entries,
        :uq_loyalty_ledger_id_account_org,
        :uq_loyalty_ledger_id_account_brand
    else
      add_index :loyalty_ledger_entries,
        %i[id loyalty_account_id brand_id],
        unique: true,
        name: :uq_loyalty_ledger_id_account_brand,
        if_not_exists: true
    end

    add_index :role_assignments,
      %i[brand_id branch_id effective_from],
      name: :ix_role_assignments_branch_effective,
      if_not_exists: true
    add_index :role_assignments,
      %i[brand_id user_id effective_from],
      name: :ix_role_assignments_user_effective,
      if_not_exists: true
    add_index :workforce_access_invitations,
      %i[brand_id status],
      name: :ix_workforce_invitations_status,
      if_not_exists: true
  end

  def restore_brand_scope_foreign_keys
    add_scope_foreign_key(
      :catalog_price_versions, %i[created_by_actor_id brand_id],
      :users, %i[id brand_id], :fk_catalog_price_versions_actor_brand
    )

    {
      customer_data_access_events: :actor_id,
      customer_consent_events: :actor_id,
      customer_service_notes: :actor_id,
      customer_privacy_cases: :opened_by_actor_id,
      customer_profiles: :created_by_actor_id
    }.each do |table, actor_column|
      add_scope_foreign_key(table, [ actor_column, :brand_id ], :users, %i[id brand_id],
        "fk_#{table}_actor_brand")
    end
    add_scope_foreign_key(
      :customer_profiles, %i[updated_by_actor_id brand_id],
      :users, %i[id brand_id], :fk_customer_profiles_updated_actor_brand
    )

    %i[
      customer_data_access_events customer_consent_events customer_service_notes
      customer_phone_admissions customer_privacy_cases
    ].each do |table|
      add_scope_foreign_key(
        table, %i[customer_profile_id brand_id],
        :customer_profiles, %i[id brand_id], "fk_#{table}_profile_brand"
      )
    end

    add_scope_foreign_key(
      :employee_branch_assignments, %i[employee_id brand_id],
      :employees, %i[id brand_id], :fk_employee_branch_assignments_employee_brand
    )
    add_scope_foreign_key(
      :employee_branch_assignments, %i[superseded_by_assignment_id brand_id employee_id],
      :employee_branch_assignments, %i[id brand_id employee_id],
      :fk_employee_branch_assignments_successor,
      deferrable: "INITIALLY DEFERRED"
    )

    add_scope_foreign_key(
      :loyalty_accounts, %i[customer_profile_id brand_id],
      :customer_profiles, %i[id brand_id], :fk_loyalty_accounts_profile_brand
    )
    %i[loyalty_adjustment_requests loyalty_ledger_entries order_loyalty_redemptions].each do |table|
      add_scope_foreign_key(
        table, %i[loyalty_account_id brand_id],
        :loyalty_accounts, %i[id brand_id], "fk_#{table}_account_brand"
      )
    end
    add_scope_foreign_key(
      :loyalty_adjustment_requests, %i[ledger_entry_id loyalty_account_id brand_id],
      :loyalty_ledger_entries, %i[id loyalty_account_id brand_id],
      :fk_loyalty_adjustments_ledger_brand
    )
    add_scope_foreign_key(
      :order_loyalty_redemptions, %i[ledger_entry_id loyalty_account_id brand_id],
      :loyalty_ledger_entries, %i[id loyalty_account_id brand_id],
      :fk_loyalty_redemptions_ledger_brand
    )
    add_scope_foreign_key(
      :loyalty_ledger_entries, %i[reversal_of_entry_id loyalty_account_id brand_id],
      :loyalty_ledger_entries, %i[id loyalty_account_id brand_id],
      :fk_loyalty_ledger_reversal_brand
    )

    %i[approved_by_user_id terminated_by_user_id user_id].each do |column|
      add_scope_foreign_key(
        :role_assignments, [ column, :brand_id ], :users, %i[id brand_id],
        "fk_role_assignments_#{column}_brand"
      )
    end
    %i[approved_by_user_id terminated_by_user_id user_id].each do |column|
      add_scope_foreign_key(
        :user_employee_links, [ column, :brand_id ], :users, %i[id brand_id],
        "fk_user_employee_links_#{column}_brand"
      )
    end
    add_scope_foreign_key(
      :user_employee_links, %i[employee_id brand_id],
      :employees, %i[id brand_id], :fk_user_employee_links_employee_brand
    )
    add_scope_foreign_key(
      :session_mfa_assurances, %i[user_id brand_id],
      :users, %i[id brand_id], :fk_session_mfa_assurances_user_brand
    )
    add_scope_foreign_key(
      :workforce_invitation_delegations, %i[manager_user_id brand_id],
      :users, %i[id brand_id], :fk_workforce_delegations_manager_brand
    )
  end

  def contract_operational_authority_constraints
    replace_check_constraint(
      :order_commercial_transition_contexts,
      :order_commercial_transition_contexts_authority_valid,
      "authority_kind IN ('branch_manager', 'staff')"
    )
    replace_check_constraint(
      :order_repricing_acceptances,
      :order_repricing_acceptances_authority_valid,
      "capability = 'pos.orders.update' AND authority_kind IN ('branch_manager', 'staff')"
    )
    execute <<~SQL
      ALTER TABLE public.payment_refund_approvals
        DROP CONSTRAINT IF EXISTS payment_refund_approvals_owner_authority;
    SQL
    replace_check_constraint(
      :payment_refund_approvals,
      :payment_refund_approvals_elevated_authority,
      "authority_kind = 'branch_manager'"
    )
    replace_check_constraint(
      :payment_settlement_transition_contexts,
      :payment_settlement_transition_authority_valid,
      <<~EXPRESSION.squish
        authority_kind IN ('branch_manager', 'staff')
        AND expected_attempt_status IN ('succeeded', 'failed')
        AND producer = 'payments.confirm_settlement'
        AND (
          (payment_method = 'cash' AND capability = 'pos.payments.cash.confirm'
            AND reconciliation_case_id IS NULL)
          OR (payment_method = 'bank_transfer'
            AND capability = 'pos.payments.reconciliation.approve'
            AND reconciliation_case_id IS NOT NULL
            AND expected_attempt_status = 'succeeded')
        )
      EXPRESSION
    )

    existing = select_value(<<~SQL)
      SELECT pg_get_constraintdef(oid)
      FROM pg_constraint
      WHERE conrelid = 'public.preparation_transition_contexts'::regclass
        AND conname = 'preparation_transition_contexts_shape'
    SQL
    normalized = existing.gsub("('owner'::character varying)::text, ", "")
    execute <<~SQL
      ALTER TABLE public.preparation_transition_contexts
        DROP CONSTRAINT preparation_transition_contexts_shape;
      ALTER TABLE public.preparation_transition_contexts
        ADD CONSTRAINT preparation_transition_contexts_shape #{normalized};
    SQL
  end

  def rename_residual_schema_objects; end

  def add_scope_foreign_key(table, columns, target, target_columns, name, deferrable: nil)
    return unless table_exists?(table)
    return unless (columns + target_columns).all? { |column| column_exists?(table, column) || column_exists?(target, column) }
    return if foreign_key_exists?(table, name: name)

    deferrable_sql = deferrable ? " DEFERRABLE #{deferrable}" : ""
    execute <<~SQL
      ALTER TABLE #{quote_table_name(table)}
      ADD CONSTRAINT #{quote_column_name(name)}
      FOREIGN KEY (#{columns.map { |column| quote_column_name(column) }.join(', ')})
      REFERENCES #{quote_table_name(target)}
        (#{target_columns.map { |column| quote_column_name(column) }.join(', ')})
      ON DELETE RESTRICT#{deferrable_sql};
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
end
