class PreparationInventoryConsumptionAdapter < Preparation::Application::Ports::InventoryConsumptionGateway
  def initialize(repository: InventoryComposition.repository)
    @repository = repository
  end

  def consume(ticket:, item:, actor_id:, idempotency_key:, recognized_at:)
    repository.consume_preparation_item(
      organization_id: ticket.organization_id,
      branch_id: ticket.branch_id,
      actor_id: actor_id,
      ticket_id: ticket.id,
      item_id: item.id,
      order_id: ticket.order_id,
      source_order_item_id: item.source_order_item_id,
      catalog_variant_id: item.variant_id,
      sold_quantity: item.quantity,
      idempotency_key: idempotency_key,
      recognized_at: recognized_at,
      consumption_id: SecureRandom.uuid,
      movement_ids: -> { SecureRandom.uuid },
      line_ids: -> { SecureRandom.uuid }
    )
  rescue Inventory::Domain::Errors::RuleViolation => error
    if %w[stock_not_initialized insufficient_stock].include?(error.code)
      raise Preparation::Domain::Errors::RuleViolation.new(
        "inventory_intervention_required",
        "Không đủ tồn kho đã xác minh để bắt đầu món.",
        details: { inventory_code: error.code }
      )
    end

    raise Preparation::Domain::Errors::RuleViolation.new(
      "service_unavailable", "Inventory consumption is temporarily unavailable"
    )
  rescue Inventory::Application::Ports::Repository::NotFound,
    ActiveRecord::ActiveRecordError
    raise Preparation::Domain::Errors::RuleViolation.new(
      "service_unavailable", "Inventory consumption is temporarily unavailable"
    )
  end

  private

  attr_reader :repository
end
