module Preparation
  module Infrastructure
    module Persistence
      class ActiveRecordMobileCommandLookup
        EXECUTION_TYPES = {
          "preparation.item.start" => "item_start",
          "preparation.item.complete" => "item_complete",
          "preparation.ticket.complete" => "ticket_complete"
        }.freeze
        SUPPORTED_OPERATIONS = [
          *EXECUTION_TYPES.keys, "preparation.handoff.ready", "preparation.handoff.complete"
        ].freeze

        def call(operation:, organization_id:, branch_id:, actor_id:, target:, idempotency_key:)
          if EXECUTION_TYPES.key?(operation)
            execution(operation:, organization_id:, branch_id:, actor_id:, target:, idempotency_key:)
          else
            handoff(operation:, organization_id:, branch_id:, actor_id:, target:, idempotency_key:)
          end
        end

        private

        def execution(operation:, organization_id:, branch_id:, actor_id:, target:, idempotency_key:)
          attributes = {
            organization_id:, branch_id:, actor_id:, idempotency_key:,
            operation_type: EXECUTION_TYPES.fetch(operation),
            preparation_ticket_id: target["ticket_id"]
          }
          attributes[:preparation_item_id] = target["item_id"] if target["kind"] == "preparation_item"
          receipt = PreparationExecutionReceiptRecord.find_by(attributes)
          return unless receipt

          {
            type: "preparation_ticket", id: receipt.preparation_ticket_id,
            version: receipt.result_ticket_version, committed_at: receipt.occurred_at
          }
        end

        def handoff(operation:, organization_id:, branch_id:, actor_id:, target:, idempotency_key:)
          event_type = operation == "preparation.handoff.ready" ? "ready_confirmed" : "handed_over"
          event = PreparationHandoffEventRecord.find_by(
            organization_id:, branch_id:, actor_id:, idempotency_key:, event_type:
          )
          return unless event
          record = PreparationHandoffRecord.find_by(
            id: event.preparation_handoff_id, organization_id:, branch_id:
          )
          return unless record
          return unless operation == "preparation.handoff.ready" ?
            target["ticket_id"] == record.preparation_ticket_id : target["handoff_id"] == record.id

          { type: "preparation_handoff", id: record.id, version: record.lock_version, committed_at: event.occurred_at }
        end
      end
    end
  end
end
