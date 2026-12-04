module Preparation
  module Application
    module Ports
      module ExecutionReceiptRepository
        Receipt = Data.define(
          :id, :organization_id, :branch_id, :ticket_id, :item_id, :operation_type,
          :idempotency_key, :request_fingerprint, :result_ticket_version,
          :result_snapshot, :actor_id, :occurred_at
        ) do
          def initialize(id: nil, **attributes)
            super(id: id, **attributes)
          end
        end

        class DuplicateSemanticKey < StandardError; end

        def find(ticket_id:, operation_type:, idempotency_key:)
          raise NotImplementedError
        end

        def add(_receipt)
          raise NotImplementedError
        end
      end
    end
  end
end
