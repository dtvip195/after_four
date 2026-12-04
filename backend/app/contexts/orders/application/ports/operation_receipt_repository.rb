module Orders
  module Application
    module Ports
      module OperationReceiptRepository
        Receipt = Data.define(
          :id,
          :branch_id,
          :order_id,
          :operation_type,
          :idempotency_key,
          :request_fingerprint,
          :result_order_version,
          :result_item_id,
          :result_metadata,
          :actor_id,
          :occurred_at
        ) do
          def initialize(id: nil, result_metadata: {}, **attributes)
            unless result_metadata.is_a?(Hash)
              raise ArgumentError, "Operation receipt metadata must be a Hash"
            end

            super(id: id, result_metadata: result_metadata.dup.freeze, **attributes)
          end
        end

        class DuplicateSemanticKey < StandardError; end

        def find(order_id:, operation_type:, idempotency_key:)
          raise NotImplementedError
        end

        def add(receipt)
          raise NotImplementedError
        end
      end
    end
  end
end
