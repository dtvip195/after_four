require "digest"
require "json"

module Orders
  module Application
    module UseCases
      class ChangeItemQuantity
        include InputValidation

        Result = Data.define(:order, :item_id, :replayed)

        def initialize(order_repository:, quote_gateway:, receipt_repository:, audit_log:, unit_of_work:, clock:)
          @order_repository = order_repository
          @quote_gateway = quote_gateway
          @receipt_repository = receipt_repository
          @audit_log = audit_log
          @unit_of_work = unit_of_work
          @clock = clock
        end

        def call(authorization:, order_id:, item_id:, quantity:, idempotency_key:, expected_version:)
          ensure_authorized!(authorization)
          input = normalize(authorization, order_id, item_id, quantity, idempotency_key, expected_version)
          result = nil
          unit_of_work.call do |transaction|
            order = order_repository.lock(input.fetch(:order_id))
            ensure_scope!(authorization, order)
            request_fingerprint = fingerprint(input)
            receipt = receipt_repository.find(
              order_id: order.id.to_s,
              operation_type: "item_update",
              idempotency_key: input.fetch(:idempotency_key)
            )
            if receipt
              ensure_replay!(receipt, request_fingerprint)
              result = Result.new(order: order, item_id: receipt.result_item_id, replayed: true)
              next
            end

            item = order.items.find { |candidate| candidate.id == input.fetch(:item_id) }
            unless item
              raise Domain::Errors::RuleViolation.new("order_item_not_found", "Order Item was not found")
            end
            before_state = OrderEvidence.item_state(item)
            now = clock.call
            quote = CommercialQuoteSupport.accepted_quote!(
              quote_gateway.quote(
                authorization: authorization,
                variant_id: item.terms.variant_id,
                selections: CommercialQuoteSupport.selections_for(item),
                at: now
              ),
              authorization
            )
            if quote.evidence_fingerprint != item.terms.evidence_fingerprint
              raise Domain::Errors::RuleViolation.new(
                "price_version_conflict",
                "Commercial terms changed and require explicit reprice acceptance"
              )
            end

            order.change_item_quantity(
              item_id: item.id,
              quantity: input.fetch(:quantity),
              expected_version: input.fetch(:expected_version),
              now: now
            )
            order_repository.save(order)
            add_receipt(order, item.id, authorization, input, request_fingerprint, now)
            audit_log.order_item_quantity_changed(
              transaction: transaction,
              order: order,
              item: item,
              authorization: authorization,
              idempotency_key: input.fetch(:idempotency_key),
              before_state: before_state,
              now: now
            )
            result = Result.new(order: order, item_id: item.id, replayed: false)
          end
          result
        end

        private

        attr_reader :order_repository, :quote_gateway, :receipt_repository, :audit_log,
          :unit_of_work, :clock

        def ensure_authorized!(authorization)
          return if Contracts::CommandAuthorization.trusted?(authorization, operation: :item_update)

          raise Domain::Errors::RuleViolation.new("forbidden", "Trusted item-update authorization is required")
        end

        def ensure_scope!(authorization, order)
          return if authorization.branch_id == order.branch_id

          raise Domain::Errors::RuleViolation.new("resource_not_found", "Order is outside authorized Branch")
        end

        def normalize(authorization, order_id, item_id, quantity, idempotency_key, expected_version)
          {
            actor_id: authorization.actor_id,
            order_id: uuid(order_id),
            item_id: uuid(item_id),
            quantity: require_json_integer!(quantity, label: "Quantity"),
            idempotency_key: require_idempotency_key!(idempotency_key),
            expected_version: Integer(expected_version)
          }
        rescue ArgumentError, TypeError
          raise Domain::Errors::RuleViolation.new("invalid_request", "Order Item update is invalid")
        end

        def uuid(value)
          canonical = value.to_s.downcase
          raise ArgumentError unless canonical.match?(Domain::Aggregates::Order::UUID_FORMAT)

          canonical
        end

        def fingerprint(input)
          Digest::SHA256.hexdigest(JSON.generate({
            version: "after_four.order.item_update.v1",
            **input
          }))
        end

        def ensure_replay!(receipt, request_fingerprint)
          return if receipt.request_fingerprint == request_fingerprint

          raise Domain::Errors::RuleViolation.new("idempotency_conflict", "Item update key has different input")
        end

        def add_receipt(order, item_id, authorization, input, request_fingerprint, now)
          receipt_repository.add(
            Ports::OperationReceiptRepository::Receipt.new(
              branch_id: order.branch_id,
              order_id: order.id.to_s,
              operation_type: "item_update",
              idempotency_key: input.fetch(:idempotency_key),
              request_fingerprint: request_fingerprint,
              result_order_version: order.lock_version,
              result_item_id: item_id,
              result_metadata: {},
              actor_id: authorization.actor_id,
              occurred_at: now
            )
          )
        end
      end
    end
  end
end
