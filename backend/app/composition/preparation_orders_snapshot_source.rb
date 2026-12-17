class PreparationOrdersSnapshotSource
  include Preparation::Application::Ports::OrderSnapshotSource

  Port = Preparation::Application::Ports::OrderSnapshotSource

  def initialize(
    query: Orders::Application::Queries::GetPreparationSnapshot.new(
      reader: Orders::Infrastructure::Persistence::ActiveRecordPreparationSnapshotReader.new,
      branch_brand_resolver: OrderingBrandScopeAdapter.new
    )
  )
    @query = query
  end

  def fetch(order_id:)
    map_result(query.call(order_id: order_id, lock: false))
  end

  def fetch_for_acceptance(order_id:)
    map_result(query.call(order_id: order_id, lock: true))
  end

  private

  attr_reader :query

  def map_result(result)
    return Port::Result.found(map_snapshot(result.snapshot)) if result.found?
    return Port::Result.not_found if result.not_found?
    return Port::Result.unsupported if result.unsupported?
    return Port::Result.inconsistent if result.inconsistent?
    return Port::Result.unavailable(result.failure_reference) if result.unavailable?

    Port::Result.inconsistent
  end

  def map_snapshot(snapshot)
    Port::Snapshot.new(
      order_id: snapshot.order_id,
      brand_id: snapshot.brand_id,
      branch_id: snapshot.branch_id,
      order_number: snapshot.order_number,
      channel: snapshot.channel,
      table_reference: snapshot.table_reference,
      order_created_at: snapshot.created_at.to_time.utc,
      source_snapshot_fingerprint: snapshot.source_snapshot_fingerprint,
      items: snapshot.items.map do |item|
        Port::Item.new(
          source_order_item_id: item.source_order_item_id,
          product_id: item.product_id,
          product_name: item.product_name,
          variant_id: item.variant_id,
          variant_name: item.variant_name,
          modifier_snapshot: item.modifier_snapshot,
          source_confirmed_at: item.confirmed_at,
          source_price_version_id: item.price_version_id,
          source_publication_decision_reference: item.publication_decision_reference,
          source_quote_evidence_fingerprint: item.quote_evidence_fingerprint,
          quantity: item.quantity,
          note: item.note
        ).freeze
      end.freeze
    ).freeze
  end
end
