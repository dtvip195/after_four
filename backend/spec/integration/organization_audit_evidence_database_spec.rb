require "rails_helper"

RSpec.describe "Organization audit evidence database contract" do
  let(:connection) { ActiveRecord::Base.connection }
  let(:organization) { create(:organization_record) }
  let(:registration_id) { SecureRandom.uuid }
  let(:event_id) { SecureRandom.uuid }
  let(:actor_user_id) { SecureRandom.uuid }

  before { insert_registration }

  it "inserts once and returns the original evidence for an identical replay" do
    inserted = append_event(event_id:)
    replayed = append_event(event_id: SecureRandom.uuid)

    expect(inserted).to include("event_id" => event_id, "disposition" => "inserted_in_current_transaction")
    expect(replayed).to include("event_id" => event_id, "disposition" => "matched_existing_in_current_snapshot")
    expect(event_count).to eq(1)
  end

  it "rejects a conflicting replay with the named uniqueness SQLSTATE" do
    append_event(event_id:)

    expect do
      ActiveRecord::Base.transaction(requires_new: true) do
        append_event(event_id: SecureRandom.uuid, outcome: "rejected")
      end
    end.to raise_error(ActiveRecord::RecordNotUnique) { |error|
      expect(sqlstate(error)).to eq("23505")
      expect(constraint_name(error)).to eq("organization_audit_events_attempt_identity_unique")
    }

    expect(event_count).to eq(1)
  end

  it "rolls an append back with its owning transaction" do
    ActiveRecord::Base.transaction(requires_new: true) do
      append_event(event_id:)
      raise ActiveRecord::Rollback
    end

    expect(event_count).to eq(0)
  end

  it "rejects update, delete, and truncate at the database boundary" do
    append_event(event_id:)

    [
      "UPDATE public.organization_audit_events SET outcome = 'rejected' WHERE id = '#{event_id}'::uuid",
      "DELETE FROM public.organization_audit_events WHERE id = '#{event_id}'::uuid",
      "TRUNCATE public.organization_audit_events, public.payment_settlement_transition_contexts, " \
        "public.preparation_settlement_contexts"
    ].each do |statement|
      expect do
        ActiveRecord::Base.transaction(requires_new: true) { connection.execute(statement) }
      end.to raise_error(ActiveRecord::StatementInvalid) { |error| expect(sqlstate(error)).to eq("23514") }
    end

    expect(event_count).to eq(1)
  end

  it "keeps catalog registration immutable" do
    expect do
      ActiveRecord::Base.transaction(requires_new: true) do
        connection.execute("UPDATE public.organization_audit_event_catalog SET metadata_max_bytes = 2048")
      end
    end.to raise_error(ActiveRecord::StatementInvalid) { |error| expect(sqlstate(error)).to eq("23514") }
  end

  def insert_registration
    connection.exec_query(<<~SQL)
      INSERT INTO public.organization_audit_event_catalog (
        registration_id, producer_key, event_type, event_version, actor_type,
        session_reference_mode, target_reference_mode, correlation_mode, causation_mode,
        idempotency_mode, system_invocation_mode, allowed_outcomes, allowed_metadata_keys,
        required_metadata_keys, metadata_max_bytes, failure_class,
        owner_decision_reference, owner_decision_date
      ) VALUES (
        '#{registration_id}'::uuid, 'test.producer', 'test.event', 1, 'human',
        'optional', 'forbidden', 'optional', 'optional', 'required', 'forbidden',
        ARRAY['recorded', 'rejected']::varchar(24)[], ARRAY[]::varchar(120)[],
        ARRAY[]::varchar(120)[], 1024, 'atomic_fail_closed',
        'test-only-registration', DATE '2026-11-27'
      )
    SQL
  end

  def append_event(event_id:, outcome: "recorded")
    connection.exec_query(<<~SQL).first
      SELECT * FROM public.audit_evidence_append_organization_event(
        '#{event_id}'::uuid, '#{organization.id}'::uuid, '#{registration_id}'::uuid,
        'atomic_fail_closed'::varchar, 'test.producer'::varchar, 'attempt-1'::varchar,
        'test.event'::varchar, 1::smallint, '2026-11-27T00:00:00Z'::timestamptz,
        '#{actor_user_id}'::uuid, NULL::uuid, NULL::uuid, NULL::uuid,
        NULL::varchar, NULL::uuid, '#{outcome}'::varchar, '{}'::jsonb
      )
    SQL
  end

  def event_count
    connection.select_value("SELECT count(*) FROM public.organization_audit_events").to_i
  end

  def sqlstate(error)
    error.cause&.result&.error_field(PG::Result::PG_DIAG_SQLSTATE)
  end

  def constraint_name(error)
    error.cause&.result&.error_field(PG::Result::PG_DIAG_CONSTRAINT_NAME)
  end
end
