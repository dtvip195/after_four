module Api
  module V1
    class PreparationTicketPresenter
      class << self
        def render_collection(page)
          page.tickets.map { |ticket| summary_resource(ticket) }
        end

        def render(ticket)
          {
            type: "preparation_ticket",
            id: ticket.id,
            attributes: lifecycle_attributes(ticket).merge(
              items: ticket.items.map { |item| item_attributes(item) }
            )
          }
        end

        def etag(ticket)
          %Q("v#{ticket.lock_version}")
        end

        private

        def summary_resource(ticket)
          {
            type: "preparation_ticket",
            id: ticket.id,
            attributes: lifecycle_attributes(ticket).merge(
              item_count: ticket.item_count,
              completed_item_count: ticket.completed_item_count
            )
          }
        end

        def lifecycle_attributes(ticket)
          {
            branch_id: ticket.branch_id,
            order_id: ticket.order_id,
            order_number: ticket.order_number,
            service_channel: ticket.service_channel,
            table_reference: ticket.table_reference,
            status: ticket.status,
            version: ticket.lock_version,
            accepted_at: timestamp(ticket.accepted_at),
            started_at: timestamp(ticket.started_at),
            completed_at: timestamp(ticket.completed_at),
            created_at: timestamp(ticket.created_at),
            updated_at: timestamp(ticket.updated_at)
          }
        end

        def item_attributes(item)
          {
            id: item.id,
            product_name: item.product_name,
            variant_name: item.variant_name,
            modifiers: item.modifier_snapshot,
            quantity: item.quantity,
            note: item.note,
            status: item.status,
            started_at: timestamp(item.started_at),
            completed_at: timestamp(item.completed_at),
            created_at: timestamp(item.created_at),
            updated_at: timestamp(item.updated_at)
          }
        end

        def timestamp(value)
          value&.iso8601(6)
        end
      end
    end
  end
end
