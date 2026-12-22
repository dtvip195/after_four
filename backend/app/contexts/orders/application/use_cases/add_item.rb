require "digest"
require "json"

module Orders
  module Application
    module UseCases
      class AddItem
        include InputValidation

        Result = Data.define(:order, :item_id, :replayed)

        def initialize(
          order_repository:,
          quote_gateway:,
          receipt_repository:,
          commercial_transition_boundary:,
          audit_log:,
          unit_of_work:,
          id_generator:,
          clock:
        )
          @order_repository = order_repository
          @quote_gateway = quote_gateway
          @receipt_repository = receipt_repository
          @commercial_transition_boundary = commercial_transition_boundary
          @audit_log = audit_log
          @unit_of_work = unit_of_work
          @id_generator = id_generator
          @clock = clock
        end

        def call(
          authorization:, order_id:, variant_id:, selections:, quantity:, note:,
          idempotency_key:, expected_version:, session_secret: nil
        )
          ensure_authorized!(authorization)
          input = normalize(
            authorization: authorization,
            order_id: order_id,
            variant_id: variant_id,
            selections: selections,
            quantity: quantity,
            note: note,
            idempotency_key: idempotency_key,
            expected_version: expected_version
          )
          result = nil
          unit_of_work.call do |transaction|
            order = order_repository.lock(input.fetch(:order_id))
            ensure_scope!(authorization, order)
            fingerprint = fingerprint(input)
            existing = receipt_repository.find(
              order_id: order.id.to_s,
              operation_type: "item_add",
              idempotency_key: input.fetch(:idempotency_key)
            )
            if existing
              ensure_replay!(existing, fingerprint)
              result = Result.new(
                order: order,
                item_id: existing.result_item_id,
                replayed: true
              )
              next
            end

            now = clock.call
            quote_result = quote_gateway.quote(
              authorization: authorization,
              variant_id: input.fetch(:variant_id),
              selections: input.fetch(:selections),
              at: now
            )
            quote = CommercialQuoteSupport.accepted_quote!(quote_result, authorization)
            terms = CommercialQuoteSupport.terms_for(quote, accepted_at: now)
            existing_item = order.items.find { |candidate| candidate.same_commercial_line?(terms:, note: input.fetch(:note)) }
            before_state = existing_item && OrderEvidence.item_state(existing_item)
            item = order.add_item(
              id: id_generator.call,
              terms: terms,
              quantity: input.fetch(:quantity),
              note: input.fetch(:note),
              expected_version: input.fetch(:expected_version),
              now: now
            )
            merged = !existing_item.nil?
            context_id = commercial_transition_boundary.open(
              transaction: transaction,
              authorization: authorization,
              operation: merged ? :item_update : :item_add,
              order_id: order.id.to_s,
              item_id: item.id,
              idempotency_key: input.fetch(:idempotency_key),
              request_fingerprint: fingerprint,
              session_secret: session_secret
            )
            order_repository.save(order)
            receipt_repository.add(
              Ports::OperationReceiptRepository::Receipt.new(
                branch_id: order.branch_id,
                order_id: order.id.to_s,
                operation_type: "item_add",
                idempotency_key: input.fetch(:idempotency_key),
                request_fingerprint: fingerprint,
                result_order_version: order.lock_version,
                result_item_id: item.id,
                result_metadata: {},
                actor_id: authorization.actor_id,
                occurred_at: now
              )
            )
            audit_receipt = if merged
              audit_log.order_item_quantity_changed(
                transaction: transaction,
                order: order,
                item: item,
                authorization: authorization,
                idempotency_key: input.fetch(:idempotency_key),
                before_state: before_state,
                now: now
              )
            else
              audit_log.order_item_added(
                transaction: transaction,
                order: order,
                item: item,
                authorization: authorization,
                idempotency_key: input.fetch(:idempotency_key),
                now: now
              )
            end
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

        attr_reader :order_repository, :quote_gateway, :receipt_repository,
          :commercial_transition_boundary, :audit_log, :unit_of_work, :id_generator, :clock

        def ensure_authorized!(authorization)
          return if Contracts::CommandAuthorization.trusted?(authorization, operation: :item_add)

          raise Domain::Errors::RuleViolation.new("forbidden", "Trusted item-add authorization is required")
        end

        def ensure_scope!(authorization, order)
          return if authorization.branch_id == order.branch_id

          raise Domain::Errors::RuleViolation.new("resource_not_found", "Order is outside authorized Branch")
        end

        def normalize(authorization:, order_id:, variant_id:, selections:, quantity:, note:, idempotency_key:, expected_version:)
          {
            actor_id: authorization.actor_id,
            order_id: canonical_uuid(order_id, "Order"),
            variant_id: canonical_uuid(variant_id, "Variant"),
            selections: normalize_selections(selections),
            quantity: require_json_integer!(quantity, label: "Quantity"),
            note: normalize_note(note),
            idempotency_key: require_idempotency_key!(idempotency_key),
            expected_version: Integer(expected_version)
          }
        rescue ArgumentError, TypeError
          raise Domain::Errors::RuleViolation.new("invalid_request", "Order Item request is invalid")
        end

        def normalize_note(value)
          return if value.nil?

          normalized = value.to_s.strip
          normalized unless normalized.empty?
        end

        def canonical_uuid(value, label)
          canonical = value.to_s.downcase
          unless canonical.match?(Domain::Aggregates::Order::UUID_FORMAT)
            raise ArgumentError, "#{label} identity is invalid"
          end

          canonical
        end

        def normalize_selections(selections)
          raise ArgumentError, "Selections must be a Hash" unless selections.is_a?(Hash)

          selections.keys.sort.to_h do |group_id|
            options = selections.fetch(group_id)
            raise ArgumentError, "Selection options must be an Array" unless options.is_a?(Array)

            [ canonical_uuid(group_id, "Modifier Group"), options.map { |id| canonical_uuid(id, "Modifier") }.sort ]
          end
        end

        def fingerprint(input)
          Digest::SHA256.hexdigest(JSON.generate({
            version: "after_four.order.item_add.v1",
            actor_id: input.fetch(:actor_id),
            order_id: input.fetch(:order_id),
            variant_id: input.fetch(:variant_id),
            selections: input.fetch(:selections),
            quantity: input.fetch(:quantity),
            note: input.fetch(:note),
            expected_version: input.fetch(:expected_version)
          }))
        end

        def ensure_replay!(receipt, fingerprint)
          return if receipt.request_fingerprint == fingerprint

          raise Domain::Errors::RuleViolation.new(
            "idempotency_conflict",
            "Idempotency key was already used with different item input"
          )
        end
      end
    end
  end
end
