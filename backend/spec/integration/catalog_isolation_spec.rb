require "rails_helper"

RSpec.describe "Package B Catalog isolation guard" do
  self.use_transactional_tests = false

  before { cleanup_database! }
  after { cleanup_database! }

  def cleanup_database!
    connection = ActiveRecord::Base.connection
    immutable_authority_truncate_guards.each do |table, trigger|
      connection.execute("ALTER TABLE #{table} DISABLE TRIGGER #{trigger}")
    end
    connection.execute(<<~SQL)
      ALTER TABLE brand_audit_events DISABLE TRIGGER brand_audit_events_reject_truncate;
      ALTER TABLE user_employee_links DISABLE TRIGGER user_employee_links_reject_truncate;
      ALTER TABLE employee_branch_assignments DISABLE TRIGGER employee_branch_assignments_reject_truncate;
      ALTER TABLE employees DISABLE TRIGGER employees_reject_truncate;
      ALTER TABLE bank_transfer_beneficiary_configurations
        DISABLE TRIGGER bank_beneficiary_configurations_reject_truncate;
      TRUNCATE TABLE bank_transfer_beneficiary_configurations, brand_audit_events,
        user_employee_links, authentication_sessions, users,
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
        categories, branches, brands CASCADE;
      ALTER TABLE user_employee_links ENABLE TRIGGER user_employee_links_reject_truncate;
      ALTER TABLE employee_branch_assignments ENABLE TRIGGER employee_branch_assignments_reject_truncate;
      ALTER TABLE employees ENABLE TRIGGER employees_reject_truncate;
      ALTER TABLE brand_audit_events ENABLE TRIGGER brand_audit_events_reject_truncate;
      ALTER TABLE bank_transfer_beneficiary_configurations
        ENABLE TRIGGER bank_beneficiary_configurations_reject_truncate;
    SQL
  ensure
    immutable_authority_truncate_guards.reverse_each do |table, trigger|
      connection&.execute("ALTER TABLE #{table} ENABLE TRIGGER #{trigger}")
    end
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
