require "rails_helper"

RSpec.describe "Package B Catalog isolation guard" do
  self.use_transactional_tests = false

  before { cleanup_database! }
  after { cleanup_database! }

  def cleanup_database!
    ActiveRecord::Base.connection.execute(<<~SQL)
      ALTER TABLE organization_audit_events DISABLE TRIGGER organization_audit_events_reject_truncate;
      ALTER TABLE brand_owner_memberships DISABLE TRIGGER brand_owner_memberships_reject_truncate;
      ALTER TABLE owner_membership_decisions DISABLE TRIGGER owner_membership_decisions_reject_truncate;
      ALTER TABLE owner_membership_proposals DISABLE TRIGGER owner_membership_proposals_reject_truncate;
      ALTER TABLE role_assignments DISABLE TRIGGER role_assignments_reject_truncate;
      ALTER TABLE user_employee_links DISABLE TRIGGER user_employee_links_reject_truncate;
      ALTER TABLE session_mfa_assurances DISABLE TRIGGER session_mfa_assurances_reject_truncate;
      ALTER TABLE employee_branch_assignments DISABLE TRIGGER employee_branch_assignments_reject_truncate;
      ALTER TABLE employees DISABLE TRIGGER employees_reject_truncate;
      ALTER TABLE bank_transfer_beneficiary_configurations
        DISABLE TRIGGER bank_beneficiary_configurations_reject_truncate;
      ALTER TABLE business_action_assurances
        DISABLE TRIGGER business_action_assurances_reject_truncate;
      ALTER TABLE business_authentication_events
        DISABLE TRIGGER business_authentication_events_reject_truncate;
      TRUNCATE TABLE business_action_assurances, business_authentication_events,
        bank_transfer_beneficiary_configurations, organization_audit_events,
        session_mfa_assurances, role_assignments, user_employee_links, authentication_sessions, users,
        employee_branch_assignments, employees, preparation_transition_contexts,
        payment_settlement_transition_contexts, preparation_dispatch_failure_evidence,
        preparation_settlement_contexts,
        preparation_delivery_contexts, preparation_dispatch_quarantines,
        preparation_execution_receipts,
        preparation_items, preparation_tickets, preparation_dispatch_attempts, preparation_dispatches,
        payment_refund_execution_attempts, payment_refund_approvals, payment_refunds,
        payment_reconciliation_decisions, payment_reconciliation_cases,
        payment_reconciliation_evidence,
        payment_review_cases, payment_attempts, payments, order_repricing_acceptances,
        order_commercial_transition_attempts, order_commercial_transition_contexts,
        order_operation_receipts, order_item_ownerships, order_items,
        outbox_events, orders, catalog_branch_menus,
        catalog_price_versions, catalog_branch_assortments, catalog_modifier_applications,
        catalog_modifier_options, catalog_modifier_groups, product_variants, products,
        categories, branches, brands, organizations CASCADE;
      ALTER TABLE session_mfa_assurances ENABLE TRIGGER session_mfa_assurances_reject_truncate;
      ALTER TABLE user_employee_links ENABLE TRIGGER user_employee_links_reject_truncate;
      ALTER TABLE role_assignments ENABLE TRIGGER role_assignments_reject_truncate;
      ALTER TABLE employee_branch_assignments ENABLE TRIGGER employee_branch_assignments_reject_truncate;
      ALTER TABLE employees ENABLE TRIGGER employees_reject_truncate;
      ALTER TABLE organization_audit_events ENABLE TRIGGER organization_audit_events_reject_truncate;
      ALTER TABLE owner_membership_decisions ENABLE TRIGGER owner_membership_decisions_reject_truncate;
      ALTER TABLE owner_membership_proposals ENABLE TRIGGER owner_membership_proposals_reject_truncate;
      ALTER TABLE brand_owner_memberships ENABLE TRIGGER brand_owner_memberships_reject_truncate;
      ALTER TABLE bank_transfer_beneficiary_configurations
        ENABLE TRIGGER bank_beneficiary_configurations_reject_truncate;
      ALTER TABLE business_action_assurances
        ENABLE TRIGGER business_action_assurances_reject_truncate;
      ALTER TABLE business_authentication_events
        ENABLE TRIGGER business_authentication_events_reject_truncate;
    SQL
  end

  it "fails closed outside READ COMMITTED" do
    brand = create(:brand_record)
    category_id = insert_category(brand.id)

    expect do
      ApplicationRecord.transaction(isolation: :repeatable_read) do
        insert_product(brand.id, category_id)
        ActiveRecord::Base.connection.execute("SET CONSTRAINTS ALL IMMEDIATE")
      end
    end.to raise_error(ActiveRecord::StatementInvalid) do |error|
      constraint = error.cause.result.error_field(PG::Result::PG_DIAG_CONSTRAINT_NAME)
      expect(constraint).to eq("catalog_integrity_requires_read_committed")
    end

    expect(ActiveRecord::Base.connection.select_value("SELECT COUNT(*) FROM products")).to eq(0)
  end

  def insert_category(brand_id)
    id = SecureRandom.uuid
    now = Time.current
    ActiveRecord::Base.connection.execute(<<~SQL)
      INSERT INTO categories
        (id, brand_id, code, name, position, lifecycle_status, lock_version, created_at, updated_at)
      VALUES
        (#{quote(id)}, #{quote(brand_id)}, 'CATEGORY', 'Category', 0, 'draft', 0, #{quote(now)}, #{quote(now)})
    SQL
    id
  end

  def insert_product(brand_id, category_id)
    now = Time.current
    ActiveRecord::Base.connection.execute(<<~SQL)
      INSERT INTO products
        (id, brand_id, category_id, code, name, lifecycle_status, lock_version, created_at, updated_at)
      VALUES
        (#{quote(SecureRandom.uuid)}, #{quote(brand_id)}, #{quote(category_id)},
         'PRODUCT', 'Product', 'draft', 0, #{quote(now)}, #{quote(now)})
    SQL
  end

  def quote(value)
    ActiveRecord::Base.connection.quote(value)
  end
end
