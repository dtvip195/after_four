module Preparation
  module Infrastructure
    module Persistence
      class ActiveRecordExecutionReceiptRepository
        include Application::Ports::ExecutionReceiptRepository

        SEMANTIC_KEY_CONSTRAINT = "index_preparation_execution_receipts_on_semantic_key"

        def initialize(
          record_class: PreparationExecutionReceiptRecord,
          snapshot_codec: PreparationExecutionSnapshotCodec.new
        )
          @record_class = record_class
          @snapshot_codec = snapshot_codec
        end

        def find(ticket_id:, operation_type:, idempotency_key:)
          record = record_class.find_by(
            preparation_ticket_id: ticket_id,
            operation_type: operation_type,
            idempotency_key: idempotency_key
          )
          record && to_receipt(record)
        end

        def add(receipt)
          attributes = receipt.to_h.except(:id, :ticket_id, :item_id, :result_snapshot).merge(
            id: receipt.id,
            preparation_ticket_id: receipt.ticket_id,
            preparation_item_id: receipt.item_id,
            result_snapshot: snapshot_codec.dump(receipt.result_snapshot),
            created_at: receipt.occurred_at
          ).compact
          to_receipt(record_class.create!(attributes))
        rescue ActiveRecord::RecordNotUnique => error
          raise unless constraint_name(error) == SEMANTIC_KEY_CONSTRAINT

          raise Application::Ports::ExecutionReceiptRepository::DuplicateSemanticKey
        end

        private

        attr_reader :record_class, :snapshot_codec

        def to_receipt(record)
          Application::Ports::ExecutionReceiptRepository::Receipt.new(
            id: record.id,
            organization_id: record.organization_id,
            branch_id: record.branch_id,
            ticket_id: record.preparation_ticket_id,
            item_id: record.preparation_item_id,
            operation_type: record.operation_type,
            idempotency_key: record.idempotency_key,
            request_fingerprint: record.request_fingerprint,
            result_ticket_version: record.result_ticket_version,
            result_snapshot: snapshot_codec.load(record.result_snapshot),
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
