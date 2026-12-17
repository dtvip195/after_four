module Orders
  module Infrastructure
    module Persistence
      class ActiveRecordMobileCommandLookup
        OPERATION_TYPES = {
          "order.create" => "draft_create",
          "order.item.add" => "item_add",
          "order.item.quantity.change" => "item_update",
          "order.item.remove" => "item_remove",
          "order.reprice" => "draft_reprice",
          "order.confirm" => "confirm"
        }.freeze
        SUPPORTED_OPERATIONS = [
          *OPERATION_TYPES.keys,
          "order.table_reference.change",
          "order.cancellation.request"
        ].freeze

        def call(operation:, brand_id:, branch_id:, actor_id:, target:, idempotency_key:)
          return cancellation(branch_id:, brand_id:, actor_id:, target:, idempotency_key:) if operation == "order.cancellation.request"
          return table_reference_change(
            branch_id:, brand_id:, actor_id:, target:, idempotency_key:
          ) if operation == "order.table_reference.change"

          operation_type = OPERATION_TYPES.fetch(operation)
          receipt = OrderOperationReceiptRecord.find_by(
            branch_id:, actor_id:, idempotency_key:, operation_type:
          )
          return unless receipt
          return unless operation == "order.create" ? target["branch_id"] == branch_id : target["order_id"] == receipt.order_id
          if operation == "order.item.quantity.change" || operation == "order.item.remove"
            return unless target["item_id"] == receipt.result_item_id
          end

          {
            type: "order", id: receipt.order_id, version: receipt.result_order_version,
            committed_at: receipt.occurred_at
          }
        rescue KeyError
          nil
        end

        private

        def table_reference_change(branch_id:, brand_id:, actor_id:, target:, idempotency_key:)
          record = OrderTableReferenceChangeRecord.find_by(
            brand_id:, branch_id:, actor_id:, idempotency_key:, order_id: target["order_id"]
          )
          return unless record

          { type: "order", id: record.order_id, version: nil, committed_at: record.occurred_at }
        end

        def cancellation(branch_id:, brand_id:, actor_id:, target:, idempotency_key:)
          record = OrderCancellationCaseRecord.find_by(
            brand_id:, branch_id:, requested_by_actor_id: actor_id,
            request_idempotency_key: idempotency_key, order_id: target["order_id"]
          )
          return unless record

          { type: "order_cancellation_case", id: record.id, version: record.lock_version, committed_at: record.requested_at }
        end
      end
    end
  end
end
