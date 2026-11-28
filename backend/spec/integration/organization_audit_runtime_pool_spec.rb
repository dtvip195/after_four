require "rails_helper"
require_relative "../support/disposable_migration_database"

RSpec.describe "Organization audit Rails runtime credential and pool" do
  self.use_transactional_tests = false

  class RuntimeRecord < ActiveRecord::Base
    self.abstract_class = true
  end

  it "authenticates a LOGIN runtime and preserves the boundary across pool lifecycle" do
    original_configuration = ActiveRecord::Base.connection_db_config.configuration_hash.deep_dup
    DisposableMigrationDatabase.open do |database|
      database.migrate!
      ids = install_fixture(database)
      password = SecureRandom.hex(32)
      roles = provision_roles(database, password:)
      record_class = runtime_record(database, roles.fetch(:runtime), password)
      wrapper = Platform::AuditEvidence::Infrastructure::OwnedTransaction.new(record_class:)
      registry = registry_for(ids)

      connection_ids = []
      first = append_through_application(wrapper:, record_class:, registry:, ids:) do |connection|
        connection_ids << connection.object_id
        expect(connection.select_value("SELECT current_user")).to eq(roles.fetch(:runtime))
      end
      replay = append_through_application(wrapper:, record_class:, registry:, ids:) do |connection|
        connection_ids << connection.object_id
      end
      expect(first.disposition).to eq(:inserted_in_current_transaction)
      expect(replay.disposition).to eq(:matched_existing_in_current_snapshot)
      expect(connection_ids.uniq.one?).to be(true)

      conflict_ids = ids.merge(event_id: SecureRandom.uuid, outcome: "rejected")
      expect do
        append_through_application(wrapper:, record_class:, registry:, ids: conflict_ids)
      end.to raise_error(Platform::AuditEvidence::Application::Errors::ConflictingReplay)

      expect_runtime_denial(record_class, "INSERT INTO organization_audit_events (id) VALUES (gen_random_uuid())")
      expect_runtime_denial(record_class, "SET ROLE #{roles.fetch(:schema_owner)}")

      rollback_ids = ids.merge(event_id: SecureRandom.uuid, attempt_key: "rollback-attempt")
      expect do
        append_through_application(wrapper:, record_class:, registry:, ids: rollback_ids) { raise "rollback" }
      end.to raise_error("rollback")
      expect(database.query_value("SELECT count(*) FROM organization_audit_events WHERE id = '#{rollback_ids.fetch(:event_id)}'")).to eq("0")

      stale_capability = nil
      wrapper.call do |capability, connection|
        stale_capability = capability
        thread_error = Thread.new do
          capability.verify!(connection:, transaction: record_class.current_transaction)
        rescue StandardError => error
          error
        end.value
        expect(thread_error).to be_a(Platform::AuditEvidence::Infrastructure::TransactionIdentityMismatch)

        fiber_error = Fiber.new do
          capability.verify!(connection:, transaction: record_class.current_transaction)
        rescue StandardError => error
          error
        end.resume
        expect(fiber_error).to be_a(Platform::AuditEvidence::Infrastructure::TransactionIdentityMismatch)
      end
      expect do
        record_class.connection_pool.with_connection do |connection|
          stale_capability.verify!(connection:, transaction: record_class.current_transaction)
        end
      end.to raise_error(Platform::AuditEvidence::Infrastructure::TransactionIdentityMismatch)

      record_class.connection_pool.disconnect!
      wrapper.call do |_capability, connection|
        expect(connection.select_value("SELECT current_user")).to eq(roles.fetch(:runtime))
      end
    ensure
      record_class&.remove_connection
      ActiveRecord::Base.establish_connection(original_configuration)
      ActiveRecord::Base.connection
    end
  end

  def install_fixture(database)
    organization_id = database.insert_reference_fixture.fetch(:organization_id)
    registration_id = SecureRandom.uuid
    database.execute(<<~SQL)
      INSERT INTO organization_audit_event_catalog (
        registration_id, producer_key, event_type, event_version, actor_type,
        session_reference_mode, target_reference_mode, correlation_mode, causation_mode,
        idempotency_mode, system_invocation_mode, allowed_outcomes, metadata_max_bytes,
        failure_class, owner_decision_reference, owner_decision_date
      ) VALUES ('#{registration_id}', 'test.producer', 'test.event', 1, 'human', 'optional',
        'forbidden', 'optional', 'optional', 'required', 'forbidden', ARRAY['recorded', 'rejected'],
        1024, 'atomic_fail_closed', 'test-only', DATE '2026-11-27')
    SQL
    {
      organization_id:, registration_id:, actor_id: SecureRandom.uuid,
      event_id: SecureRandom.uuid, attempt_key: "pool-attempt"
    }
  end

  def provision_roles(database, password:)
    suffix = database.name.delete_prefix("after_four_migration_evidence_test_").downcase
    roles = {
      schema_owner: "af_schema_owner_#{suffix}", function_owner: "af_function_owner_#{suffix}",
      runtime: "af_runtime_#{suffix}"
    }
    database.track_owned_roles!(*roles.values)
    database.execute(<<~SQL)
      CREATE ROLE #{roles.fetch(:schema_owner)} NOLOGIN NOINHERIT;
      CREATE ROLE #{roles.fetch(:function_owner)} NOLOGIN NOINHERIT;
      CREATE ROLE #{roles.fetch(:runtime)} LOGIN NOINHERIT PASSWORD '#{password}';
      REVOKE CREATE ON SCHEMA public FROM PUBLIC;
      GRANT USAGE, CREATE ON SCHEMA public TO #{roles.fetch(:schema_owner)};
      GRANT USAGE ON SCHEMA public TO #{roles.fetch(:runtime)}, #{roles.fetch(:function_owner)};
      ALTER TABLE organization_audit_event_catalog OWNER TO #{roles.fetch(:schema_owner)};
      ALTER TABLE organization_audit_events OWNER TO #{roles.fetch(:schema_owner)};
      ALTER FUNCTION audit_evidence_append_organization_event(
        uuid, uuid, uuid, varchar, varchar, varchar, varchar, smallint, timestamptz,
        uuid, uuid, uuid, uuid, varchar, uuid, varchar, jsonb
      ) OWNER TO #{roles.fetch(:function_owner)};
      GRANT SELECT ON organization_audit_event_catalog TO #{roles.fetch(:function_owner)};
      GRANT SELECT, INSERT ON organization_audit_events TO #{roles.fetch(:function_owner)};
      GRANT EXECUTE ON FUNCTION audit_evidence_outcomes_well_formed(text[]),
        audit_evidence_metadata_keys_well_formed(text[]) TO #{roles.fetch(:function_owner)};
      GRANT EXECUTE ON FUNCTION audit_evidence_append_organization_event(
        uuid, uuid, uuid, varchar, varchar, varchar, varchar, smallint, timestamptz,
        uuid, uuid, uuid, uuid, varchar, uuid, varchar, jsonb
      ) TO #{roles.fetch(:runtime)};
    SQL
    roles
  end

  def runtime_record(database, username, password)
    RuntimeRecord.establish_connection(database.rails_configuration(username:, password:))
    RuntimeRecord
  end

  def registry_for(ids)
    registration = Platform::AuditEvidence::Domain::Registration.new(
      registration_id: ids.fetch(:registration_id), failure_class: "atomic_fail_closed",
      producer_key: "test.producer", event_type: "test.event", event_version: 1
    )
    Object.new.tap { |registry| registry.define_singleton_method(:fetch) { |_operation| registration } }
  end

  def append_through_application(wrapper:, record_class:, registry:, ids:)
    wrapper.call do |capability, connection|
      yield connection if block_given?
      appender = Platform::AuditEvidence::Infrastructure::PostgresqlAppender.new(
        connection:, transaction: record_class.current_transaction, capability:
      )
      Platform::AuditEvidence::Application::Append.new(
        registration_registry: registry, appender:, identifier_source: -> { ids.fetch(:event_id) }
      ).call(request: request_for(ids))
    end
  end

  def request_for(ids)
    Platform::AuditEvidence::Application::Contracts::AppendRequest.new(
      organization_reference: Platform::AuditEvidence::Domain::OrganizationReference.new(ids.fetch(:organization_id)),
      actor_evidence: Platform::AuditEvidence::Domain::HumanActorEvidence.new(user_id: ids.fetch(:actor_id), session_id: nil),
      producer_operation: :test,
      event_draft: Platform::AuditEvidence::Domain::EventDraft.new(
        stable_attempt_key: ids.fetch(:attempt_key), occurred_at: Time.utc(2026, 11, 27),
        target_type: nil, target_id: nil, correlation_id: nil, causation_id: nil,
        outcome: ids.fetch(:outcome, "recorded"), metadata: {}
      )
    )
  end

  def expect_runtime_denial(record_class, sql)
    record_class.connection_pool.with_connection { |connection| connection.execute(sql) }
    raise "expected PostgreSQL denial"
  rescue ActiveRecord::StatementInvalid => error
    expect(error.cause.result.error_field(PG::Result::PG_DIAG_SQLSTATE)).to eq("42501")
  end
end
