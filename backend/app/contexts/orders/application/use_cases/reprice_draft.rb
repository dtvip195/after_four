require "digest"
require "json"

module Orders
  module Application
    module UseCases
      class RepriceDraft
        include InputValidation

        Result = Data.define(:order, :replayed, :changed_item_ids)

        def initialize(order_repository:, quote_gateway:, receipt_repository:, audit_log:, unit_of_work:, clock:)
          @order_repository = order_repository
          @quote_gateway = quote_gateway
          @receipt_repository = receipt_repository
          @audit_log = audit_log
          @unit_of_work = unit_of_work
          @clock = clock
        end

        def call(authorization:, order_id:, idempotency_key:, expected_version:)
          ensure_authorized!(authorization)
          input = normalize(authorization, order_id, idempotency_key, expected_version)
          result = nil
          unit_of_work.call do
            order = order_repository.lock(input.fetch(:order_id))
            ensure_scope!(authorization, order)
            request_fingerprint = Digest::SHA256.hexdigest(JSON.generate({
              version: "after_four.order.draft_reprice.v1",
              **input
            }))
            receipt = receipt_repository.find(
              order_id: order.id.to_s,
              operation_type: "draft_reprice",
              idempotency_key: input.fetch(:idempotency_key)
            )
            if receipt
              unless receipt.request_fingerprint == request_fingerprint
                raise Domain::Errors::RuleViolation.new("idempotency_conflict", "Reprice key has different input")
              end
              result = Result.new(
                order: order,
                replayed: true,
                changed_item_ids: Array(receipt.result_metadata.fetch("changed_item_ids", [])).freeze
              )
              next
            end

            now = clock.call
            replacements = order.items.to_h do |item|
              quote = CommercialQuoteSupport.accepted_quote!(
                quote_gateway.quote(
                  authorization: authorization,
                  variant_id: item.terms.variant_id,
                  selections: CommercialQuoteSupport.selections_for(item),
                  at: now
                ),
                authorization
              )
              [ item.id, CommercialQuoteSupport.terms_for(quote, accepted_at: now) ]
            end
            changed_ids = replacements.filter_map do |item_id, terms|
              item_id if order.items.find { |item| item.id == item_id }.terms.evidence_fingerprint != terms.evidence_fingerprint
            end
            order.reprice_items(
              replacements: replacements,
              expected_version: input.fetch(:expected_version),
              now: now
            )
            order_repository.save(order)
            receipt_repository.add(
              receipt_for(order, authorization, input, request_fingerprint, changed_ids, now)
            )
            audit_log.order_draft_repriced(
              order: order,
              changed_item_ids: changed_ids,
              actor_id: authorization.actor_id,
              idempotency_key: input.fetch(:idempotency_key),
              now: now
            )
            result = Result.new(order: order, replayed: false, changed_item_ids: changed_ids.freeze)
          end
          result
        end

        private

        attr_reader :order_repository, :quote_gateway, :receipt_repository, :audit_log,
          :unit_of_work, :clock

        def ensure_authorized!(authorization)
          return if Contracts::CommandAuthorization.trusted?(authorization, operation: :draft_reprice)

          raise Domain::Errors::RuleViolation.new("forbidden", "Trusted reprice authorization is required")
        end

        def ensure_scope!(authorization, order)
          return if authorization.branch_id == order.branch_id

          raise Domain::Errors::RuleViolation.new("resource_not_found", "Order is outside authorized Branch")
        end

        def normalize(authorization, order_id, idempotency_key, expected_version)
          canonical = order_id.to_s.downcase
          raise ArgumentError unless canonical.match?(Domain::Aggregates::Order::UUID_FORMAT)

          {
            actor_id: authorization.actor_id,
            order_id: canonical,
            idempotency_key: require_idempotency_key!(idempotency_key),
            expected_version: Integer(expected_version)
          }
        rescue ArgumentError, TypeError
          raise Domain::Errors::RuleViolation.new("invalid_request", "Draft reprice request is invalid")
        end

        def receipt_for(order, authorization, input, request_fingerprint, changed_ids, now)
          Ports::OperationReceiptRepository::Receipt.new(
            branch_id: order.branch_id,
            order_id: order.id.to_s,
            operation_type: "draft_reprice",
            idempotency_key: input.fetch(:idempotency_key),
            request_fingerprint: request_fingerprint,
            result_order_version: order.lock_version,
            result_item_id: nil,
            result_metadata: { "changed_item_ids" => changed_ids },
            actor_id: authorization.actor_id,
            occurred_at: now
          )
        end
      end
    end
  end
end
