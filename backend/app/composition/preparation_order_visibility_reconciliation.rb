class PreparationOrderVisibilityReconciliation
  Result = Data.define(:checked, :updated, :remaining, :batches, :mismatches, :complete?)

  def initialize(
    connection: ActiveRecord::Base.connection,
    diagnostic_limit: 100
  )
    @connection = connection
    @diagnostic_limit = bounded_integer(diagnostic_limit, :diagnostic_limit, maximum: 1_000)
  end

  def call
    ensure_source_backfill_complete!
    rows = mismatch_rows
    diagnostics = summarize(rows)
    remaining = diagnostics.sum { |entry| entry.fetch(:count) }
    Result.new(
      checked: rows.length, updated: 0, remaining:, batches: 1, mismatches: diagnostics,
      complete?: remaining.zero?
    )
  end

  def mismatch_report
    summarize(mismatch_rows)
  end

  private

  attr_reader :connection, :diagnostic_limit

  def mismatch_rows
    connection.exec_query(
      mismatch_sql,
      "preparation visibility mismatch diagnostics",
      [
        ActiveRecord::Relation::QueryAttribute.new(
          "diagnostic_limit", diagnostic_limit, ActiveRecord::Type::Integer.new
        )
      ]
    ).to_a
  end

  def mismatch_sql
    <<~SQL
      SELECT tickets.id::text AS ticket_id,
             tickets.order_id::text AS order_id,
             tickets.brand_id::text AS ticket_brand_id,
             tickets.branch_id::text AS ticket_branch_id,
             tickets.order_created_at,
             sources.brand_id::text AS source_brand_id,
             sources.branch_id::text AS source_branch_id,
             sources.order_created_at AS source_order_created_at
        FROM public.preparation_tickets AS tickets
        LEFT JOIN public.orders_preparation_visibility_sources AS sources ON sources.order_id = tickets.order_id
       WHERE tickets.order_created_at IS NULL
          OR sources.order_id IS NULL
          OR sources.brand_id IS DISTINCT FROM tickets.brand_id
          OR sources.branch_id IS DISTINCT FROM tickets.branch_id
          OR sources.order_created_at IS NULL
          OR tickets.order_created_at IS DISTINCT FROM sources.order_created_at
       ORDER BY tickets.id
       LIMIT $1
    SQL
  end

  def ensure_source_backfill_complete!
    status = connection.select_value(<<~SQL)
      SELECT status FROM public.orders_preparation_visibility_backfill_runs WHERE id = 1
    SQL
    return if status == "complete"

    raise ActiveRecord::MigrationError,
      "Order visibility source backfill is not complete (status=#{status || 'missing'})"
  end

  def summarize(rows)
    rows.group_by { |row| mismatch_kind(row) }.map do |kind, entries|
      { kind:, count: entries.length, sample_ticket_ids: entries.first(10).map { |entry| entry.fetch("ticket_id") } }
    end
  end

  def mismatch_kind(row)
    return "missing_order" if row["source_order_created_at"].nil? && row["source_brand_id"].nil?
    return "brand_branch_mismatch" if row["source_brand_id"] != row["ticket_brand_id"]
    return "branch_mismatch" if row["source_branch_id"] != row["ticket_branch_id"]
    return "invalid_source_timestamp" if row["source_order_created_at"].nil?
    return "missing_snapshot" if row["order_created_at"].nil?

    "snapshot_mismatch"
  end

  def bounded_integer(value, name, maximum: nil)
    integer = Integer(value)
    if integer <= 0 || (maximum && integer > maximum)
      raise ArgumentError, "#{name} is outside the supported range"
    end
    integer
  rescue TypeError, ArgumentError
    raise ArgumentError, "#{name} is outside the supported range"
  end
end
