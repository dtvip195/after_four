require "digest"

module Orders
  module Application
    module UseCases
      class CreateDraft
        include InputValidation

        Result = Data.define(:order, :payment_reference, :replayed)

        def initialize(
          order_repository:, receipt_repository:, commercial_transition_boundary:, audit_log:,
          unit_of_work:, id_generator:, order_number_token_generator:, clock:
        )
          @order_repository = order_repository
          @receipt_repository = receipt_repository
          @commercial_transition_boundary = commercial_transition_boundary
          @audit_log = audit_log
          @unit_of_work = unit_of_work
          @id_generator = id_generator
          @order_number_token_generator = order_number_token_generator
          @clock = clock
        end

        def call(
          authorization:, channel:, currency_code:, idempotency_key:, table_reference: nil,
          session_secret: nil
        )
          ensure_authorized!(authorization)
          input = normalize(
            authorization: authorization,
            channel: channel,
            currency_code: currency_code,
            idempotency_key: idempotency_key,
            table_reference: table_reference
          )
          existing = order_repository.find_by_creation_key(
            branch_id: authorization.branch_id,
            idempotency_key: input.fetch(:idempotency_key)
          )
          return replay(existing, input) if existing

          now = clock.call
          order_number = Domain::ValueObjects::OrderNumber.generate(token: order_number_token_generator.call)
          request_fingerprint = fingerprint(input)
          order = build_order(authorization, input, order_number, request_fingerprint, now)
          unit_of_work.call do |transaction|
            context_id = commercial_transition_boundary.open(
              transaction: transaction,
              authorization: authorization,
              operation: :draft_create,
              order_id: order.id.to_s,
              item_id: nil,
              idempotency_key: input.fetch(:idempotency_key),
              request_fingerprint: request_fingerprint,
              session_secret: session_secret
            )
            order_repository.add(order)
            receipt_repository.add(
              Ports::OperationReceiptRepository::Receipt.new(
                branch_id: order.branch_id,
                order_id: order.id.to_s,
                operation_type: "draft_create",
                idempotency_key: input.fetch(:idempotency_key),
                request_fingerprint: request_fingerprint,
                result_order_version: order.lock_version,
                result_item_id: nil,
                actor_id: authorization.actor_id,
                occurred_at: now
              )
            )
            audit_receipt = audit_log.order_created(
              transaction: transaction,
              order: order,
              authorization: authorization,
              now: now
            )
            commercial_transition_boundary.complete(
              transaction: transaction,
              context_id: context_id,
              audit_receipt: audit_receipt
            ) if context_id
          end
          Result.new(order: order, payment_reference: nil, replayed: false)
        rescue Ports::OrderRepository::DuplicateCreationKey
          replay(
            order_repository.find_by_creation_key(
              branch_id: authorization.branch_id,
              idempotency_key: input.fetch(:idempotency_key)
            ),
            input
          )
        end

        private

        attr_reader :order_repository, :receipt_repository, :commercial_transition_boundary,
          :audit_log, :unit_of_work, :id_generator, :order_number_token_generator, :clock

        def ensure_authorized!(authorization)
          return if Contracts::CommandAuthorization.trusted?(authorization, operation: :draft_create)

          raise Domain::Errors::RuleViolation.new("forbidden", "Trusted Draft creation authorization is required")
        end

        def normalize(authorization:, channel:, currency_code:, idempotency_key:, table_reference:)
          normalized_channel = channel.to_s
          normalized_table_reference = Domain::ValueObjects::TableReference.optional(table_reference)&.to_s
          if normalized_channel != "dine_in" && normalized_table_reference
            raise Domain::Errors::RuleViolation.new(
              "invalid_table_reference",
              "Only a dine-in Order may have a table reference"
            )
          end
          input = {
            actor_id: authorization.actor_id,
            channel: normalized_channel,
            currency_code: currency_code.to_s.upcase,
            idempotency_key: require_idempotency_key!(idempotency_key),
            table_reference: normalized_table_reference
          }
          unless input.fetch(:currency_code) == "VND"
            raise Domain::Errors::RuleViolation.new(
              "invalid_request",
              "Initial POS 2D Orders require VND"
            )
          end
          input
        rescue ArgumentError
          raise Domain::Errors::RuleViolation.new(
            "invalid_table_reference",
            "Table reference must contain at most 32 printable characters"
          )
        end

        def build_order(authorization, input, order_number, request_fingerprint, now)
          Domain::Aggregates::Order.draft(
            id: id_generator.call,
            branch_id: authorization.branch_id,
            created_by_actor_id: authorization.actor_id,
            order_number: order_number,
            channel: Domain::ValueObjects::ServiceChannel.new(input.fetch(:channel)),
            table_reference: input.fetch(:table_reference),
            total: Domain::ValueObjects::OrderTotal.new(
              amount: 0,
              currency_code: input.fetch(:currency_code)
            ),
            creation_idempotency_key: input.fetch(:idempotency_key),
            creation_request_fingerprint: request_fingerprint,
            created_at: now
          )
        rescue ArgumentError
          raise Errors::InvalidDraft.new(
            attributes: {
              branch_id: authorization.branch_id,
              created_by_actor_id: authorization.actor_id,
              order_number: order_number.to_s,
              channel: input.fetch(:channel),
              status: "draft",
              total_amount: 0,
              currency_code: input.fetch(:currency_code),
              creation_idempotency_key: input.fetch(:idempotency_key),
              creation_request_fingerprint: request_fingerprint,
              created_at: now,
              updated_at: now
            }
          )
        end

        def replay(order, input)
          unless order && order.creation_request_fingerprint == fingerprint(input)
            raise Domain::Errors::RuleViolation.new(
              "idempotency_conflict",
              "Idempotency key was already used with different Draft creation input"
            )
          end

          Result.new(order: order, payment_reference: nil, replayed: true)
        end

        def fingerprint(input)
          Digest::SHA256.hexdigest([
            "after_four.order.create.v2",
            input.fetch(:actor_id),
            input.fetch(:channel),
            input.fetch(:currency_code),
            input.fetch(:table_reference)
          ].join("\n"))
        end
      end
    end
  end
end
