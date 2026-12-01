require "rails_helper"

RSpec.describe "Organization audit evidence unregistered event" do
  let(:connection) { ActiveRecord::Base.connection }

  it "fails closed with AUE01 and writes no event for an unregistered event" do
    expect(catalog_count).to be >= 1

    expect { append_unregistered_event_in_savepoint }
      .to raise_error(ActiveRecord::StatementInvalid) { |error| expect(sqlstate(error)).to eq("AUE01") }

    expect(event_count).to eq(0)
  end

  def catalog_count
    connection.select_value("SELECT count(*) FROM public.organization_audit_event_catalog").to_i
  end

  def event_count
    connection.select_value("SELECT count(*) FROM public.organization_audit_events").to_i
  end

  def append_unregistered_event
    values = {
      event_id: SecureRandom.uuid,
      organization_id: SecureRandom.uuid,
      registration_id: SecureRandom.uuid,
      actor_user_id: SecureRandom.uuid
    }

    connection.execute(<<~SQL)
      SELECT *
        FROM public.audit_evidence_append_organization_event(
          #{connection.quote(values.fetch(:event_id))}::uuid,
          #{connection.quote(values.fetch(:organization_id))}::uuid,
          #{connection.quote(values.fetch(:registration_id))}::uuid,
          'registration_missing'::varchar,
          'test.producer'::varchar,
          'attempt-1'::varchar,
          'test.event'::varchar,
          1::smallint,
          '2026-11-27T00:00:00Z'::timestamptz,
          #{connection.quote(values.fetch(:actor_user_id))}::uuid,
          NULL::uuid,
          NULL::uuid,
          NULL::uuid,
          NULL::varchar,
          NULL::uuid,
          'recorded'::varchar,
          '{}'::jsonb
        )
    SQL
  end

  def append_unregistered_event_in_savepoint
    ActiveRecord::Base.transaction(requires_new: true) { append_unregistered_event }
  end

  def sqlstate(error)
    error.cause&.result&.error_field(PG::Result::PG_DIAG_SQLSTATE)
  end
end
