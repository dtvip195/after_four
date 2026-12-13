require "digest"
require "json"

module Orders
  module Application
    module UseCases
      class Confirm
        include InputValidation

        Result = Data.define(:order, :payment_reference, :replayed)

        def initialize(
          order_repository:, quote_gateway:, payment_gateway:, receipt_repository:,
          commercial_transition_boundary:, audit_log:, unit_of_work:, payment_window:, clock:
        )
          @order_repository = order_repository
          @quote_gateway = quote_gateway
          @payment_gateway = payment_gateway
          @receipt_repository = receipt_repository
          @commercial_transition_boundary = commercial_transition_boundary
          @audit_log = audit_log
          @unit_of_work = unit_of_work
          @payment_window = payment_window
          @clock = clock
        end

        def call(
          authorization:, order_id:, idempotency_key:, expected_version:, session_secret: nil
        )
          ensure_authorized!(authorization)
          normalized_order_id = canonical_order_id(order_id)
          key = require_idempotency_key!(idempotency_key)
          version = Integer(expected_version)
          result = nil

          unit_of_work.call do |transaction|
            order = order_repository.lock(normalized_order_id)
            ensure_scope!(authorization, order)
            request_fingerprint = fingerprint(
              authorization: authorization,
              order: order,
              idempotency_key: key,
              expected_version: version
            )

            if order.confirmation_idempotency_key == key
              order.confirm(
                idempotency_key: key,
                expected_version: version,
                now: order.confirmed_at,
                payment_window: payment_window,
                request_fingerprint: request_fingerprint
              )
              result = Result.new(
                order: order,
                payment_reference: payment_gateway.reference_for_order(order_id: order.id.to_s),
                replayed: true
              )
              next
            end

            now = clock.call
            revalidate_items!(authorization, order, now)
            before_state = OrderEvidence.order_state(order)
            context_id = commercial_transition_boundary.open(
              transaction: transaction,
              authorization: authorization,
              operation: :confirm,
              order_id: order.id.to_s,
              item_id: nil,
              idempotency_key: key,
              request_fingerprint: request_fingerprint,
              session_secret: session_secret
            )
            outcome = order.confirm(
              idempotency_key: key,
              expected_version: version,
              now: now,
              payment_window: payment_window,
              request_fingerprint: request_fingerprint
            )
            payment_reference = payment_gateway.create_or_lock_target(
              order_id: order.id.to_s,
              amount: order.total.amount,
              currency_code: order.total.currency_code,
              now: now
            )
            order_repository.save(order)
            receipt_repository.add(
              Ports::OperationReceiptRepository::Receipt.new(
                branch_id: order.branch_id,
                order_id: order.id.to_s,
                operation_type: "confirm",
                idempotency_key: key,
                request_fingerprint: request_fingerprint,
                result_order_version: order.lock_version,
                result_item_id: nil,
                actor_id: authorization.actor_id,
                occurred_at: now
              )
            )
            audit_receipt = audit_log.order_confirmed(
              transaction: transaction,
              order: order,
              authorization: authorization,
              before_state: before_state,
              now: now
            )
            commercial_transition_boundary.complete(
              transaction: transaction,
              context_id: context_id,
              audit_receipt: audit_receipt
            ) if context_id
            result = Result.new(
              order: order,
              payment_reference: payment_reference,
              replayed: outcome == :replayed
            )
          end
          result
        rescue Ports::PaymentGateway::TargetConflict
          raise Domain::Errors::RuleViolation.new(
            "payment_target_conflict",
            "Existing Payment is not an exact unused Order target"
          )
        rescue Ports::UnitOfWork::Conflict
          raise Domain::Errors::RuleViolation.new(
            "concurrent_modification",
            "Order changed while confirmation was being evaluated"
          )
        rescue Ports::UnitOfWork::IncompatibleIsolation
          raise Domain::Errors::RuleViolation.new(
            "incompatible_transaction_isolation",
            "Order confirmation requires repeatable-read isolation"
          )
        rescue ArgumentError, TypeError
          raise Domain::Errors::RuleViolation.new("invalid_request", "Order confirmation request is invalid")
        end

        private

        attr_reader :order_repository, :quote_gateway, :payment_gateway, :receipt_repository,
          :commercial_transition_boundary, :audit_log, :unit_of_work, :payment_window, :clock

        def ensure_authorized!(authorization)
          return if Contracts::CommandAuthorization.trusted?(authorization, operation: :confirm)

          raise Domain::Errors::RuleViolation.new("forbidden", "Trusted confirmation authorization is required")
        end

        def ensure_scope!(authorization, order)
          return if authorization.branch_id == order.branch_id

          raise Domain::Errors::RuleViolation.new("resource_not_found", "Order is outside authorized Branch")
        end

        def canonical_order_id(value)
          canonical = value.to_s.downcase
          raise ArgumentError unless canonical.match?(Domain::Aggregates::Order::UUID_FORMAT)

          canonical
        end

        def fingerprint(authorization:, order:, idempotency_key:, expected_version:)
          Digest::SHA256.hexdigest(JSON.generate({
            version: "after_four.order.confirm.v2",
            actor_id: authorization.actor_id,
            order_id: order.id.to_s,
            idempotency_key: idempotency_key,
            expected_version: expected_version,
            item_evidence: order.items.sort_by(&:id).map do |item|
              [ item.id, item.terms.evidence_fingerprint, item.quantity ]
            end,
            customer_profile_id: order.customer_profile_id,
            gross_total_amount: order.gross_total_amount,
            loyalty_redemption_amount: order.loyalty_redemption_amount
          }))
        end

        def revalidate_items!(authorization, order, now)
          order.items.each do |item|
            quote = CommercialQuoteSupport.accepted_quote!(
              quote_gateway.quote(
                authorization: authorization,
                variant_id: item.terms.variant_id,
                selections: CommercialQuoteSupport.selections_for(item),
                at: now
              ),
              authorization
            )
            next if quote.evidence_fingerprint == item.terms.evidence_fingerprint

            raise Domain::Errors::RuleViolation.new(
              "price_version_conflict",
              "Commercial terms changed; explicitly reprice the Draft before confirmation"
            )
          end
        end
      end
    end
  end
end
