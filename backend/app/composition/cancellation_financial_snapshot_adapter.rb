class CancellationFinancialSnapshotAdapter
  Snapshot = Orders::Application::Ports::CancellationFinancialReader::Snapshot
  SNAPSHOT_SQL = <<~SQL.freeze
    SELECT * FROM public.payment_order_cancellation_financial_snapshot(
      ?::varchar, ?::uuid, ?::uuid, ?::uuid, ?::uuid, ?::varchar,
      ?::varchar, ?::uuid, ?::uuid, ?::uuid, ?::timestamptz, ?::uuid
    )
  SQL

  def call(authorization:, order_id:, session_secret:)
    row = ApplicationRecord.connection.select_one(
      ApplicationRecord.sanitize_sql_array([
        SNAPSHOT_SQL,
        session_secret,
        authorization.actor_id,
        authorization.brand_id,
        authorization.branch_id,
        authorization.session_id,
        authorization.capability,
        authorization.authority_kind.to_s,
        authorization.membership_reference,
        authorization.employee_reference,
        authorization.assurance_reference,
        authorization.authorized_at,
        order_id
      ])
    ).fetch_values(
      "financial_state", "refundable_amount", "currency_code",
      "successful_refund_amount", "blockers"
    )
    raw_blockers = row.fetch(4)
    blockers = if raw_blockers.is_a?(Array)
      raw_blockers
    else
      PG::TextDecoder::Array.new.decode(raw_blockers)
    end
    Snapshot.new(
      state: row.fetch(0),
      refundable_amount: Integer(row.fetch(1)),
      currency_code: row.fetch(2),
      successful_refund_amount: Integer(row.fetch(3)),
      blockers: blockers.freeze
    )
  end
end
