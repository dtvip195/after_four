require "rails_helper"
require_relative "../support/disposable_migration_database"

RSpec.describe "POS 2D Order-Payment lifecycle migration" do
  PRE_POS_2D_VERSION = "20261204106000"
  LIFECYCLE_VERSION = "20261204120000"
  COMMERCIAL_EVIDENCE_VERSION = "20261204121000"
  COMMERCIAL_HARDENING_VERSION = "20261204122000"
  EMPTY_DRAFT_HARDENING_VERSION = "20261204123000"
  REPRICING_EVIDENCE_VERSION = "20261204124000"
  AUDIT_REGISTRATION_VERSION = "20261204125000"
  PERMANENT_IDENTITY_VERSION = "20261204126000"
  TRANSITION_CONTRACT_VERSION = "20261204127000"

  it "preserves a populated legacy Draft without fabricating a Payment" do
    DisposableMigrationDatabase.open do |database|
      database.migrate!(target: PRE_POS_2D_VERSION)
      ids = database.insert_reference_fixture
      order_id = insert_order(database, branch_id: ids.fetch(:branch_id), status: "draft")

      database.migrate!(target: LIFECYCLE_VERSION)

      expect(database.query_value("SELECT status FROM orders WHERE id = '#{order_id}'")).to eq("draft")
      expect(database.query_value("SELECT total_amount FROM orders WHERE id = '#{order_id}'")).to eq("80000")
      expect(database.query_value("SELECT count(*) FROM payments WHERE order_id = '#{order_id}'")).to eq("0")
    end
  end

  it "refuses populated history with a Confirmed Order missing Payment and changes nothing" do
    DisposableMigrationDatabase.open do |database|
      database.migrate!(target: PRE_POS_2D_VERSION)
      ids = database.insert_reference_fixture
      order_id = insert_order(database, branch_id: ids.fetch(:branch_id), status: "confirmed")

      result = database.migrate!(target: LIFECYCLE_VERSION, allow_failure: true)

      expect(result).not_to be_success
      expect("#{result.stdout}\n#{result.stderr}").to include("missing required Payment rows")
      expect(database.migration_versions).not_to include(LIFECYCLE_VERSION)
      expect(database.query_value("SELECT status FROM orders WHERE id = '#{order_id}'")).to eq("confirmed")
      expect(database.query_value("SELECT count(*) FROM payments WHERE order_id = '#{order_id}'")).to eq("0")
    end
  end

  it "preserves populated commercial evidence while hardening timestamps and replay metadata" do
    DisposableMigrationDatabase.open do |database|
      database.migrate!(target: COMMERCIAL_EVIDENCE_VERSION)
      ids = database.insert_reference_fixture
      order_id = insert_order(database, branch_id: ids.fetch(:branch_id), status: "draft")
      item_id = SecureRandom.uuid
      receipt_id = SecureRandom.uuid
      actor_id = SecureRandom.uuid
      quoted_at = Time.utc(2026, 12, 4, 10, 0, 0)

      item_binds = [
        item_id, order_id, SecureRandom.uuid, SecureRandom.uuid, SecureRandom.uuid,
        SecureRandom.uuid, SecureRandom.uuid, quoted_at, quoted_at
      ]
      database.execute(<<~SQL, item_binds)
        INSERT INTO order_items
          (id, order_id, category_id, category_name_snapshot, product_id, product_name_snapshot,
           variant_id, variant_name_snapshot, modifier_snapshot, price_version_id,
           publication_decision_reference, unit_price_amount, quantity, line_total_amount,
           currency_code, menu_revision, quote_evaluated_at, quote_accepted_at,
           quote_evidence_fingerprint, created_at, updated_at)
        VALUES
          ($1, $2, $3, 'Coffee', $4, 'Latte', $5, 'Regular', '[]'::jsonb, $6, $7,
           80000, 1, 80000, 'VND', 1, $8, $8, '#{"b" * 64}', $9, $9)
      SQL
      receipt_binds = [ receipt_id, ids.fetch(:branch_id), order_id, item_id, actor_id, quoted_at, quoted_at ]
      database.execute(<<~SQL, receipt_binds)
        INSERT INTO order_operation_receipts
          (id, branch_id, order_id, operation_type, idempotency_key, request_fingerprint,
           result_order_version, result_item_id, actor_id, occurred_at, created_at, updated_at)
        VALUES
          ($1, $2, $3, 'item_add', 'migration-receipt', '#{"c" * 64}',
           0, $4, $5, $6, $7, $7)
      SQL
      database.migrate!(target: COMMERCIAL_HARDENING_VERSION)

      expect(database.query_value(<<~SQL)).to eq("timestamp with time zone")
        SELECT format_type(a.atttypid, a.atttypmod)
          FROM pg_attribute a
         WHERE a.attrelid = 'order_items'::regclass
           AND a.attname = 'quote_evaluated_at'
      SQL
      expect(database.query_value(<<~SQL)).to eq("2026-12-04 10:00:00")
        SELECT to_char(quote_evaluated_at AT TIME ZONE 'UTC', 'YYYY-MM-DD HH24:MI:SS')
          FROM order_items WHERE id = '#{item_id}'
      SQL
      expect(database.query_value(<<~SQL)).to eq("{}")
        SELECT result_metadata::text FROM order_operation_receipts WHERE id = '#{receipt_id}'
      SQL
    end
  end

  it "fails closed when populated POS 2D history contains a positive empty Draft" do
    DisposableMigrationDatabase.open do |database|
      database.migrate!(target: COMMERCIAL_HARDENING_VERSION)
      ids = database.insert_reference_fixture
      order_id = insert_order(database, branch_id: ids.fetch(:branch_id), status: "draft")

      result = database.migrate!(target: EMPTY_DRAFT_HARDENING_VERSION, allow_failure: true)

      expect(result).not_to be_success
      expect("#{result.stdout}\n#{result.stderr}").to include(
        "POS 2D integrity preflight found an empty Order with a nonzero total"
      )
      expect(database.migration_versions).not_to include(EMPTY_DRAFT_HARDENING_VERSION)
      expect(database.query_value("SELECT total_amount FROM orders WHERE id = '#{order_id}'")).to eq("80000")
      expect(database.query_value("SELECT count(*) FROM order_items WHERE order_id = '#{order_id}'")).to eq("0")
    end
  end

  it "adds an empty append-only repricing ledger without fabricating historical acceptance" do
    DisposableMigrationDatabase.open do |database|
      database.migrate!(target: COMMERCIAL_HARDENING_VERSION)
      ids = database.insert_reference_fixture
      order_id = insert_order(database, branch_id: ids.fetch(:branch_id), status: "draft")
      database.execute("UPDATE orders SET total_amount = 0 WHERE id = '#{order_id}'")

      database.migrate!(target: REPRICING_EVIDENCE_VERSION)

      expect(database.query_value("SELECT count(*) FROM order_repricing_acceptances")).to eq("0")
      expect(database.query_value("SELECT total_amount FROM orders WHERE id = '#{order_id}'")).to eq("0")
    end
  end

  it "preserves existing schema-1 history while protecting all later schema-2 history" do
    DisposableMigrationDatabase.open do |database|
      database.migrate!(target: AUDIT_REGISTRATION_VERSION)
      ids = database.insert_reference_fixture
      legacy_order_id = insert_order(
        database,
        branch_id: ids.fetch(:branch_id),
        status: "draft",
        commercial_schema_version: 1
      )

      database.migrate!(target: PERMANENT_IDENTITY_VERSION)

      expect(database.query_value(<<~SQL)).to eq("1")
        SELECT commercial_schema_version
          FROM orders
         WHERE id = '#{legacy_order_id}'
      SQL
      expect(database.query_value("SELECT count(*) FROM order_item_ownerships")).to eq("0")
    end
  end

  it "backfills permanent ownership and refuses identity reuse after legitimate removal" do
    DisposableMigrationDatabase.open do |database|
      database.migrate!(target: AUDIT_REGISTRATION_VERSION)
      ids = database.insert_reference_fixture
      first_order_id = insert_order(
        database,
        branch_id: ids.fetch(:branch_id),
        status: "draft",
        total_amount: 0
      )
      second_order_id = insert_order(
        database,
        branch_id: ids.fetch(:branch_id),
        status: "draft",
        total_amount: 0
      )
      item_id = SecureRandom.uuid
      database.with_sql_connection do |connection|
        connection.exec("BEGIN")
        insert_item(connection, order_id: first_order_id, item_id: item_id)
        connection.exec("UPDATE orders SET total_amount = 80000 WHERE id = '#{first_order_id}'")
        connection.exec("COMMIT")
      end

      database.migrate!(target: PERMANENT_IDENTITY_VERSION)

      expect(database.query_value(<<~SQL)).to eq(first_order_id)
        SELECT order_id FROM order_item_ownerships WHERE order_item_id = '#{item_id}'
      SQL
      database.with_sql_connection do |connection|
        connection.exec("BEGIN")
        connection.exec("DELETE FROM order_items WHERE id = '#{item_id}'")
        connection.exec("UPDATE orders SET total_amount = 0 WHERE id = '#{first_order_id}'")
        connection.exec("COMMIT")
      end
      expect(database.query_value(<<~SQL)).to eq("t")
        SELECT retired_at IS NOT NULL
          FROM order_item_ownerships
         WHERE order_item_id = '#{item_id}'
      SQL

      expect do
        database.with_sql_connection do |connection|
          insert_item(connection, order_id: second_order_id, item_id: item_id)
        end
      end.to raise_error(PG::UniqueViolation, /order_item_identity_already_claimed/)
      expect(database.query_value(<<~SQL)).to eq(first_order_id)
        SELECT order_id FROM order_item_ownerships WHERE order_item_id = '#{item_id}'
      SQL
    end
  end

  it "adds an empty transition contract without fabricating acceptance or actor provenance" do
    DisposableMigrationDatabase.open do |database|
      database.migrate!(target: PERMANENT_IDENTITY_VERSION)
      ids = database.insert_reference_fixture
      legacy_order_id = insert_order(
        database,
        branch_id: ids.fetch(:branch_id),
        status: "draft",
        commercial_schema_version: 1
      )

      database.migrate!(target: TRANSITION_CONTRACT_VERSION)

      expect(database.query_value("SELECT count(*) FROM order_commercial_transition_contexts")).to eq("0")
      expect(database.query_value("SELECT count(*) FROM order_commercial_transition_attempts")).to eq("0")
      expect(database.query_value("SELECT count(*) FROM order_repricing_acceptances")).to eq("0")
      expect(database.query_value(<<~SQL)).to eq("1")
        SELECT commercial_schema_version FROM orders WHERE id = '#{legacy_order_id}'
      SQL
    end
  end

  it "fails closed before changing schema when historical acceptance lacks trusted provenance" do
    DisposableMigrationDatabase.open do |database|
      database.migrate!(target: PERMANENT_IDENTITY_VERSION)
      ids = database.insert_reference_fixture
      order_id = insert_order(
        database,
        branch_id: ids.fetch(:branch_id),
        status: "draft",
        total_amount: 0
      )
      item_id = SecureRandom.uuid
      receipt_id = SecureRandom.uuid
      actor_id = SecureRandom.uuid
      now = Time.utc(2026, 12, 4, 10, 0, 0)
      after_price_id = SecureRandom.uuid
      after_publication_reference = SecureRandom.uuid

      database.with_sql_connection do |connection|
        connection.exec("BEGIN")
        insert_item(
          connection,
          order_id:,
          item_id:,
          price_version_id: after_price_id,
          publication_reference: after_publication_reference
        )
        connection.exec("UPDATE orders SET total_amount = 80000 WHERE id = '#{order_id}'")
        connection.exec_params(<<~SQL, [ receipt_id, ids.fetch(:branch_id), order_id, item_id, actor_id, now ])
          INSERT INTO order_operation_receipts (
            id, branch_id, order_id, operation_type, idempotency_key, request_fingerprint,
            result_order_version, result_item_id, actor_id, occurred_at, created_at, updated_at
          ) VALUES (
            $1, $2, $3, 'draft_reprice', 'historical-acceptance-proof', '#{"c" * 64}',
            1, $4, $5, $6, $6, $6
          )
        SQL
        acceptance_binds = [
          SecureRandom.uuid, ids.fetch(:branch_id), order_id, item_id,
          SecureRandom.uuid, after_price_id, SecureRandom.uuid, after_publication_reference,
          actor_id, now, SecureRandom.uuid
        ]
        connection.exec_params(<<~SQL, acceptance_binds)
          INSERT INTO order_repricing_acceptances (
            id, branch_id, order_id, order_item_id, operation_type, idempotency_key,
            acceptance_sequence, before_price_version_id, after_price_version_id,
            before_evidence_fingerprint, after_evidence_fingerprint,
            before_unit_price_amount, after_unit_price_amount,
            before_publication_decision_reference, after_publication_decision_reference,
            currency_code, quantity, actor_id, accepted_at, correlation_id, created_at, updated_at
          ) VALUES (
            $1, $2, $3, $4, 'draft_reprice', 'historical-acceptance-proof',
            1, $5, $6, '#{"a" * 64}', '#{"b" * 64}', 70000, 80000,
            $7, $8, 'VND', 1, $9, $10, $11, $10, $10
          )
        SQL
        connection.exec("COMMIT")
      end
      schema_before = database.preexisting_schema_fingerprint

      result = database.migrate!(target: TRANSITION_CONTRACT_VERSION, allow_failure: true)

      expect(result).not_to be_success
      expect("#{result.stdout}\n#{result.stderr}").to include(
        "cannot invent provenance for existing acceptance rows"
      )
      expect(database.migration_versions).not_to include(TRANSITION_CONTRACT_VERSION)
      expect(database.preexisting_schema_fingerprint).to eq(schema_before)
      expect(database.query_value("SELECT to_regclass('order_commercial_transition_contexts') IS NULL"))
        .to eq("t")
      expect(database.query_value("SELECT count(*) FROM order_repricing_acceptances")).to eq("1")
    end
  end

  def insert_order(database, branch_id:, status:, commercial_schema_version: nil, total_amount: 80000)
    id = SecureRandom.uuid
    actor_id = SecureRandom.uuid
    now = Time.utc(2026, 12, 4, 10, 0, 0)
    confirmation = status == "confirmed"
    binds = [
      id, branch_id, actor_id, "migration-#{id}", now,
      confirmation ? "confirm-#{id}" : nil,
      confirmation ? now : nil,
      confirmation ? now + 300 : nil
    ]
    schema_column = commercial_schema_version ? ", commercial_schema_version" : ""
    schema_value = commercial_schema_version ? ", #{commercial_schema_version}" : ""
    database.execute(<<~SQL, binds)
      INSERT INTO orders
        (id, branch_id, created_by_actor_id, order_number, channel, status,
         total_amount, currency_code, creation_idempotency_key#{schema_column},
         creation_request_fingerprint, confirmation_idempotency_key,
         confirmed_at, payment_expires_at, lock_version, created_at, updated_at)
      VALUES
        ($1, $2, $3, 'AF-MIGRATION-#{id.first(8)}', 'takeaway', '#{status}',
         #{total_amount}, 'VND', $4#{schema_value}, '#{"a" * 64}', $6, $7, $8, 0, $5, $5)
    SQL
    id
  end

  def insert_item(
    connection, order_id:, item_id:, price_version_id: SecureRandom.uuid,
    publication_reference: SecureRandom.uuid
  )
    now = Time.utc(2026, 12, 4, 10, 0, 0)
    binds = [
      item_id, order_id, SecureRandom.uuid, SecureRandom.uuid, SecureRandom.uuid,
      price_version_id, publication_reference, now
    ]
    connection.exec_params(<<~SQL, binds)
      INSERT INTO order_items
        (id, order_id, category_id, category_name_snapshot, product_id, product_name_snapshot,
         variant_id, variant_name_snapshot, modifier_snapshot, price_version_id,
         publication_decision_reference, unit_price_amount, quantity, line_total_amount,
         currency_code, menu_revision, quote_evaluated_at, quote_accepted_at,
         quote_evidence_fingerprint, created_at, updated_at)
      VALUES
        ($1, $2, $3, 'Coffee', $4, 'Latte', $5, 'Regular', '[]'::jsonb, $6, $7,
         80000, 1, 80000, 'VND', 1, $8, $8, '#{"b" * 64}', $8, $8)
    SQL
  end
end
