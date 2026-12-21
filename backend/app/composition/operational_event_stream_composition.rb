# Read-only integration projection used by the operational SSE endpoint.
# It deliberately returns only change notifications; clients fetch the
# authorised resource through the existing branch-scoped APIs.
module OperationalEventStreamComposition
  module_function

  def events(branch_id:, since:)
    ticket_events = Preparation::Infrastructure::Persistence::PreparationTicketRecord
      .where(branch_id:)
      .where("updated_at > ?", since)
      .order(:updated_at, :id)
      .limit(100)
      .pluck(:id, :created_at, :updated_at)
      .map do |id, created_at, updated_at|
        {
          type: created_at > since ? "preparation_ticket.created" : "preparation_ticket.updated",
          id:, updated_at: updated_at.iso8601(6)
        }
      end

    order_events = Orders::Infrastructure::Persistence::OrderRecord
      .where(branch_id:)
      .where("updated_at > ?", since)
      .order(:updated_at, :id)
      .limit(100)
      .pluck(:id, :updated_at)
      .map { |id, updated_at| { type: "order.updated", id:, updated_at: updated_at.iso8601(6) } }

    (ticket_events + order_events).sort_by { |event| [ event.fetch(:updated_at), event.fetch(:id) ] }
  end
end
