module Orders
  module Infrastructure
    module Persistence
      class ActiveRecordOperationReceiptRepository
        include Application::Ports::OperationReceiptRepository

        SEMANTIC_KEY_CONSTRAINT = "index_order_operation_receipts_on_semantic_key"

        def find(order_id:, operation_type:, idempotency_key:)
          record = OrderOperationReceiptRecord.find_by(
            order_id: order_id,
            operation_type: operation_type,
            idempotency_key: idempotency_key
          )
          record && to_receipt(record)
        end

        def add(receipt)
          attributes = receipt.to_h.compact
          to_receipt(OrderOperationReceiptRecord.create!(attributes))
        rescue ActiveRecord::RecordNotUnique => error
          raise unless constraint_name(error) == SEMANTIC_KEY_CONSTRAINT

          raise Application::Ports::OperationReceiptRepository::DuplicateSemanticKey
        end

        private

        def to_receipt(record)
          Application::Ports::OperationReceiptRepository::Receipt.new(
            id: record.id,
            branch_id: record.branch_id,
            order_id: record.order_id,
            operation_type: record.operation_type,
            idempotency_key: record.idempotency_key,
            request_fingerprint: record.request_fingerprint,
            result_order_version: record.result_order_version,
            result_item_id: record.result_item_id,
            result_metadata: record.result_metadata,
            actor_id: record.actor_id,
            occurred_at: record.occurred_at
          )
        end

        def constraint_name(error)
          error.cause&.result&.error_field(PG::Result::PG_DIAG_CONSTRAINT_NAME)
        end
      end
    end
  end
end
