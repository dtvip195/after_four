require "time"

module Preparation
  module Infrastructure
    module Persistence
      class PreparationExecutionSnapshotCodec
        SNAPSHOT_KEYS = %w[
          accepted_at branch_id completed_at created_at id items lock_version order_id order_number
          started_at status updated_at
        ].freeze
        ITEM_KEYS = %w[
          completed_at created_at id modifier_snapshot note product_name quantity started_at status
          updated_at variant_name
        ].freeze

        def dump(ticket)
          {
            "id" => ticket.id,
            "branch_id" => ticket.branch_id,
            "order_id" => ticket.order_id,
            "order_number" => ticket.order_number,
            "status" => ticket.status,
            "accepted_at" => timestamp(ticket.accepted_at),
            "started_at" => timestamp(ticket.started_at),
            "completed_at" => timestamp(ticket.completed_at),
            "lock_version" => ticket.lock_version,
            "created_at" => timestamp(ticket.created_at),
            "updated_at" => timestamp(ticket.updated_at),
            "items" => ticket.items.map { |item| dump_item(item) }
          }
        end

        def load(value)
          validate_hash!(value, SNAPSHOT_KEYS)
          items = value.fetch("items")
          raise ArgumentError, "receipt snapshot Items are invalid" unless items.is_a?(Array) && !items.empty?

          Application::Contracts::PreparationTicketDetail.new(
            id: value.fetch("id"),
            branch_id: value.fetch("branch_id"),
            order_id: value.fetch("order_id"),
            order_number: value.fetch("order_number"),
            status: value.fetch("status"),
            accepted_at: parse_time(value.fetch("accepted_at")),
            started_at: parse_time(value.fetch("started_at")),
            completed_at: parse_time(value.fetch("completed_at")),
            lock_version: value.fetch("lock_version"),
            created_at: parse_time(value.fetch("created_at")),
            updated_at: parse_time(value.fetch("updated_at")),
            items: items.map { |item| load_item(item) }
          )
        end

        private

        def dump_item(item)
          {
            "id" => item.id,
            "product_name" => item.product_name,
            "variant_name" => item.variant_name,
            "modifier_snapshot" => item.modifier_snapshot,
            "quantity" => item.quantity,
            "note" => item.note,
            "status" => item.status,
            "started_at" => timestamp(item.started_at),
            "completed_at" => timestamp(item.completed_at),
            "created_at" => timestamp(item.created_at),
            "updated_at" => timestamp(item.updated_at)
          }
        end

        def load_item(value)
          validate_hash!(value, ITEM_KEYS)
          Application::Contracts::PreparationItemView.new(
            id: value.fetch("id"),
            product_name: value.fetch("product_name"),
            variant_name: value.fetch("variant_name"),
            modifier_snapshot: value.fetch("modifier_snapshot"),
            quantity: value.fetch("quantity"),
            note: value.fetch("note"),
            status: value.fetch("status"),
            started_at: parse_time(value.fetch("started_at")),
            completed_at: parse_time(value.fetch("completed_at")),
            created_at: parse_time(value.fetch("created_at")),
            updated_at: parse_time(value.fetch("updated_at"))
          )
        end

        def validate_hash!(value, keys)
          unless value.is_a?(Hash) && value.keys.sort == keys
            raise ArgumentError, "receipt snapshot shape is invalid"
          end
        end

        def timestamp(value)
          value&.iso8601(6)
        end

        def parse_time(value)
          value.nil? ? nil : Time.iso8601(value).utc
        end
      end
    end
  end
end
