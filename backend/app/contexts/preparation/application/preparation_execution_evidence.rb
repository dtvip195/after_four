require "json"

module Preparation
  module Application
    module PreparationExecutionEvidence
      module_function

      def state(ticket)
        {
          "ticket_id" => ticket.id,
          "status" => ticket.status,
          "version" => ticket.lock_version,
          "started_at" => timestamp(ticket.started_at),
          "completed_at" => timestamp(ticket.completed_at),
          "items" => ticket.items.map do |item|
            {
              "item_id" => item.id,
              "status" => item.status,
              "started_at" => timestamp(item.started_at),
              "completed_at" => timestamp(item.completed_at)
            }
          end
        }
      end

      def canonical_json(value)
        JSON.generate(value)
      end

      def snapshot(ticket)
        Contracts::PreparationTicketDetail.new(
          id: ticket.id,
          branch_id: ticket.branch_id,
          order_id: ticket.order_id,
          order_number: ticket.order_number,
          status: ticket.status,
          accepted_at: ticket.accepted_at,
          started_at: ticket.started_at,
          completed_at: ticket.completed_at,
          lock_version: ticket.lock_version,
          created_at: ticket.created_at,
          updated_at: ticket.updated_at,
          items: ticket.items.map do |item|
            Contracts::PreparationItemView.new(
              id: item.id,
              product_name: item.product_name,
              variant_name: item.variant_name,
              modifier_snapshot: item.modifier_snapshot,
              quantity: item.quantity,
              note: item.note,
              status: item.status,
              started_at: item.started_at,
              completed_at: item.completed_at,
              created_at: item.created_at,
              updated_at: item.updated_at
            )
          end
        )
      end

      def timestamp(value)
        value&.iso8601(6)
      end
      private_class_method :timestamp
    end
  end
end
