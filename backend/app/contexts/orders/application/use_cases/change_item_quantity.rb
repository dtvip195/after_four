require "digest"
require "json"

module Orders
  module Application
    module UseCases
      class ChangeItemQuantity
        include InputValidation

        Result = Data.define(:order, :item_id, :replayed)

        def initialize(
          order_repository:, quote_gateway:, receipt_repository:, repricing_acceptance_repository:,
          commercial_transition_boundary:, audit_log:, unit_of_work:, id_generator:, clock:
        )
          @order_repository = order_repository
          @quote_gateway = quote_gateway
          @receipt_repository = receipt_repository
          @repricing_acceptance_repository = repricing_acceptance_repository
          @commercial_transition_boundary = commercial_transition_boundary
          @audit_log = audit_log
          @unit_of_work = unit_of_work
          @id_generator = id_generator
          @clock = clock
        end

        def call(
          authorization:, order_id:, item_id:, quantity:, idempotency_key:, expected_version:,
          session_secret: nil
        )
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
            before_terms = item.terms
            before_quantity = item.quantity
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

            context_id = if before_quantity != input.fetch(:quantity)
              commercial_transition_boundary.open(
                transaction: transaction,
                authorization: authorization,
                operation: :item_update,
                order_id: order.id.to_s,
                item_id: item.id,
                idempotency_key: input.fetch(:idempotency_key),
                request_fingerprint: request_fingerprint,
                session_secret: session_secret
              )
            end

            order.change_item_quantity(
              item_id: item.id,
              quantity: input.fetch(:quantity),
              expected_version: input.fetch(:expected_version),
              now: now
            )
            order_repository.save(order)
            stored_receipt = add_receipt(order, item.id, authorization, input, request_fingerprint, now)
            audit_receipt = audit_log.order_item_quantity_changed(
              transaction: transaction,
              order: order,
              item: item,
              authorization: authorization,
              idempotency_key: input.fetch(:idempotency_key),
              before_state: before_state,
              now: now
            )
            if context_id
              commercial_transition_boundary.complete(
                transaction: transaction,
                context_id: context_id,
                audit_receipt: audit_receipt
              )
            elsif before_quantity != item.quantity
              acceptance = acceptance_for(
                order: order,
                item: item,
                before_terms: before_terms,
                before_quantity: before_quantity,
                authorization: authorization,
                input: input,
                request_fingerprint: request_fingerprint,
                receipt: stored_receipt,
                audit_receipt: audit_receipt,
                before_state: before_state,
                now: now
              )
              repricing_acceptance_repository.append_all([ acceptance ])
            end
            result = Result.new(order: order, item_id: item.id, replayed: false)
          end
          result
        end

        private

        attr_reader :order_repository, :quote_gateway, :receipt_repository,
          :repricing_acceptance_repository, :commercial_transition_boundary, :audit_log,
          :unit_of_work, :id_generator, :clock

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

        def acceptance_for(
          order:, item:, before_terms:, before_quantity:, authorization:, input:,
          request_fingerprint:, receipt:, audit_receipt:, before_state:, now:
        )
          after_state = OrderEvidence.item_state(item)
          id = id_generator.call
          Ports::RepricingAcceptanceRepository::Acceptance.new(
            id: id,
            transition_id: id,
            organization_id: authorization.organization_id,
            branch_id: order.branch_id,
            order_id: order.id.to_s,
            order_item_id: item.id,
            operation_type: "item_update",
            idempotency_key: input.fetch(:idempotency_key),
            acceptance_sequence: repricing_acceptance_repository.next_sequence_for(
              order_item_id: item.id
            ),
            before_price_version_id: before_terms.price_version_id,
            after_price_version_id: item.terms.price_version_id,
            before_evidence_fingerprint: before_terms.evidence_fingerprint,
            after_evidence_fingerprint: item.terms.evidence_fingerprint,
            before_unit_price_amount: before_terms.unit_price_amount,
            after_unit_price_amount: item.terms.unit_price_amount,
            before_publication_decision_reference: before_terms.publication_decision_reference,
            after_publication_decision_reference: item.terms.publication_decision_reference,
            currency_code: item.terms.currency_code,
            quantity: item.quantity,
            before_quantity: before_quantity,
            after_quantity: item.quantity,
            actor_id: authorization.actor_id,
            accepted_at: now,
            correlation_id: authorization.correlation_id,
            operation_receipt_id: receipt.id,
            session_id: authorization.session_id,
            capability: authorization.capability,
            authority_kind: authorization.authority_kind.to_s,
            role_assignment_reference: authorization.role_assignment_reference,
            employee_reference: authorization.employee_reference,
            assurance_reference: authorization.assurance_reference,
            request_fingerprint: request_fingerprint,
            before_state_digest: OrderEvidence.digest(before_state),
            after_state_digest: OrderEvidence.digest(after_state),
            audit_event_id: audit_receipt.event_id,
            producer_key: "orders.pos_operations",
            event_type: "orders.order.item_quantity_changed",
            event_version: 1
          )
        end
      end
    end
  end
end
