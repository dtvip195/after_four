require "digest"
require "json"

module Orders
  module Application
    module UseCases
      class RemoveItem
        include InputValidation

        Result = Data.define(:order, :item_id, :replayed)

        def initialize(
          order_repository:, receipt_repository:, commercial_transition_boundary:,
          audit_log:, unit_of_work:, clock:
        )
          @order_repository = order_repository
          @receipt_repository = receipt_repository
          @commercial_transition_boundary = commercial_transition_boundary
          @audit_log = audit_log
          @unit_of_work = unit_of_work
          @clock = clock
        end

        def call(
          authorization:, order_id:, item_id:, idempotency_key:, expected_version:,
          session_secret: nil
        )
          ensure_authorized!(authorization)
          input = normalize(authorization, order_id, item_id, idempotency_key, expected_version)
          result = nil
          unit_of_work.call do |transaction|
            order = order_repository.lock(input.fetch(:order_id))
            ensure_scope!(authorization, order)
            request_fingerprint = Digest::SHA256.hexdigest(JSON.generate({
              version: "after_four.order.item_remove.v1",
              **input
            }))
            receipt = receipt_repository.find(
              order_id: order.id.to_s,
              operation_type: "item_remove",
              idempotency_key: input.fetch(:idempotency_key)
            )
            if receipt
              unless receipt.request_fingerprint == request_fingerprint
                raise Domain::Errors::RuleViolation.new("idempotency_conflict", "Item removal key has different input")
              end
              result = Result.new(order: order, item_id: receipt.result_item_id, replayed: true)
              next
            end

            now = clock.call
            item = order.remove_item(
              item_id: input.fetch(:item_id),
              expected_version: input.fetch(:expected_version),
              now: now
            )
            context_id = commercial_transition_boundary.open(
              transaction: transaction,
              authorization: authorization,
              operation: :item_remove,
              order_id: order.id.to_s,
              item_id: item.id,
              idempotency_key: input.fetch(:idempotency_key),
              request_fingerprint: request_fingerprint,
              session_secret: session_secret
            )
            order_repository.save(order)
            receipt_repository.add(receipt_for(order, item, authorization, input, request_fingerprint, now))
            audit_receipt = audit_log.order_item_removed(
              transaction: transaction,
              order: order,
              item: item,
              authorization: authorization,
              idempotency_key: input.fetch(:idempotency_key),
              now: now
            )
            commercial_transition_boundary.complete(
              transaction: transaction,
              context_id: context_id,
              audit_receipt: audit_receipt
            ) if context_id
            result = Result.new(order: order, item_id: item.id, replayed: false)
          end
          result
        end

        private

        attr_reader :order_repository, :receipt_repository, :commercial_transition_boundary,
          :audit_log, :unit_of_work, :clock

        def ensure_authorized!(authorization)
          return if Contracts::CommandAuthorization.trusted?(authorization, operation: :item_remove)

          raise Domain::Errors::RuleViolation.new("forbidden", "Trusted item-removal authorization is required")
        end

        def ensure_scope!(authorization, order)
          return if authorization.branch_id == order.branch_id

          raise Domain::Errors::RuleViolation.new("resource_not_found", "Order is outside authorized Branch")
        end

        def normalize(authorization, order_id, item_id, idempotency_key, expected_version)
          {
            actor_id: authorization.actor_id,
            order_id: uuid(order_id),
            item_id: uuid(item_id),
            idempotency_key: require_idempotency_key!(idempotency_key),
            expected_version: Integer(expected_version)
          }
        rescue ArgumentError, TypeError
          raise Domain::Errors::RuleViolation.new("invalid_request", "Order Item removal is invalid")
        end

        def uuid(value)
          canonical = value.to_s.downcase
          raise ArgumentError unless canonical.match?(Domain::Aggregates::Order::UUID_FORMAT)

          canonical
        end

        def receipt_for(order, item, authorization, input, request_fingerprint, now)
          Ports::OperationReceiptRepository::Receipt.new(
            branch_id: order.branch_id,
            order_id: order.id.to_s,
            operation_type: "item_remove",
            idempotency_key: input.fetch(:idempotency_key),
            request_fingerprint: request_fingerprint,
            result_order_version: order.lock_version,
            result_item_id: item.id,
            result_metadata: {},
            actor_id: authorization.actor_id,
            occurred_at: now
          )
        end
      end
    end
  end
end
