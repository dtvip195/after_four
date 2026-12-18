require "digest"
require "json"

module Preparation
  module Application
    module UseCases
      class ExecutePreparationOperation
        Result = Data.define(:ticket, :replayed) do
          def replayed? = replayed
        end

        OPERATION_TYPES = {
          item_start: "item_start",
          item_complete: "item_complete",
          ticket_complete: "ticket_complete"
        }.freeze
        AUDIT_OPERATIONS = {
          item_start: :item_started,
          item_complete: :item_completed,
          ticket_complete: :ticket_completed
        }.freeze

        def initialize(
          operation:, ticket_repository:, receipt_repository:, audit_log:, unit_of_work:, clock:,
          transition_boundary:, inventory_consumption_gateway: nil
        )
          raise ArgumentError, "Preparation operation is invalid" unless OPERATION_TYPES.key?(operation)

          @operation = operation
          @ticket_repository = ticket_repository
          @receipt_repository = receipt_repository
          @audit_log = audit_log
          @unit_of_work = unit_of_work
          @clock = clock
          @transition_boundary = transition_boundary
          @inventory_consumption_gateway = inventory_consumption_gateway
        end

        def call(
          authorization:, ticket_id:, idempotency_key:, expected_version:, item_id: nil,
          session_secret: nil
        )
          ensure_authorized!(authorization)
          input = normalize(
            authorization: authorization,
            ticket_id: ticket_id,
            item_id: item_id,
            idempotency_key: idempotency_key,
            expected_version: expected_version
          )
          result = nil
          unit_of_work.call do |transaction|
            ticket = ticket_repository.lock(input.fetch(:ticket_id))
            ensure_scope!(authorization, ticket)
            request_fingerprint = fingerprint(input)
            receipt = receipt_repository.find(
              ticket_id: ticket.id,
              operation_type: operation_type,
              idempotency_key: input.fetch(:idempotency_key)
            )
            if receipt
              ensure_replay!(receipt, request_fingerprint)
              result = Result.new(ticket: receipt.result_snapshot, replayed: true)
              next
            end

            before_state = PreparationExecutionEvidence.state(ticket)
            occurred_at = clock.call
            transition_context = transition_boundary.open_execution(
              connection: transaction.connection,
              authorization: authorization,
              operation: operation,
              ticket_id: ticket.id,
              item_id: input.fetch(:item_id),
              idempotency_key: input.fetch(:idempotency_key),
              request_fingerprint: request_fingerprint,
              before_state: before_state,
              session_secret: session_secret
            )
            item = item_for_consumption(ticket, input)
            apply(ticket, authorization, input, occurred_at)
            consume_inventory(ticket, item, authorization, input, occurred_at)
            ticket_repository.save(ticket)
            snapshot = PreparationExecutionEvidence.snapshot(ticket)
            receipt_repository.add(
              build_receipt(ticket, snapshot, authorization, input, request_fingerprint, occurred_at)
            )
            audit_receipt = audit_log.public_send(
              AUDIT_OPERATIONS.fetch(operation),
              transaction: transaction,
              ticket: ticket,
              item_id: input.fetch(:item_id),
              authorization: authorization,
              idempotency_key: input.fetch(:idempotency_key),
              before_state: before_state,
              after_state: PreparationExecutionEvidence.state(ticket),
              now: occurred_at
            )
            transition_boundary.complete_execution(
              connection: transaction.connection,
              context_id: transition_context,
              audit_receipt: audit_receipt
            )
            result = Result.new(ticket: snapshot, replayed: false)
          end
          result
        rescue Ports::UnitOfWork::Conflict
          raise Domain::Errors::RuleViolation.new(
            "concurrent_modification",
            "Preparation Ticket was modified concurrently"
          )
        rescue Ports::UnitOfWork::IntegrityFailure,
          Ports::TransitionBoundary::RuntimeSecurityControlFailure
          raise Domain::Errors::RuleViolation.new(
            "service_unavailable",
            "Preparation execution is temporarily unavailable"
          )
        end

        private

        attr_reader :operation, :ticket_repository, :receipt_repository, :audit_log,
          :unit_of_work, :clock, :transition_boundary, :inventory_consumption_gateway

        def item_for_consumption(ticket, input)
          return unless operation == :item_start

          ticket.items.find { |item| item.id == input.fetch(:item_id) }
        end

        def consume_inventory(ticket, item, authorization, input, occurred_at)
          return unless operation == :item_start && item && inventory_consumption_gateway

          inventory_consumption_gateway.consume(
            ticket: ticket,
            item: item,
            actor_id: authorization.actor_id,
            idempotency_key: input.fetch(:idempotency_key),
            recognized_at: occurred_at
          )
        end

        def ensure_authorized!(authorization)
          return if Contracts::CommandAuthorization.trusted?(authorization, operation: operation)

          raise Domain::Errors::RuleViolation.new(
            "forbidden",
            "Trusted Preparation execution authorization is required"
          )
        end

        def ensure_scope!(authorization, ticket)
          scope = authorization.visibility_scope
          visible = scope.mode == :all ||
            (ticket.order_created_at >= scope.starts_at && ticket.order_created_at < scope.ends_at)
          return if visible && authorization.brand_id == ticket.brand_id &&
            authorization.branch_id == ticket.branch_id

          raise Domain::Errors::RuleViolation.new(
            "resource_not_found",
            "Preparation Ticket is outside the authorized Branch"
          )
        end

        def normalize(authorization:, ticket_id:, item_id:, idempotency_key:, expected_version:)
          normalized_item_id = item_id && uuid(item_id)
          if operation == :ticket_complete && normalized_item_id
            raise ArgumentError
          end
          if operation != :ticket_complete && normalized_item_id.nil?
            raise ArgumentError
          end
          key = idempotency_key.to_s
          unless key.length.between?(16, 200) && key.match?(/\A[\x21-\x7E]+\z/)
            raise ArgumentError
          end
          version = Integer(expected_version)
          raise ArgumentError if version.negative?

          {
            actor_id: authorization.actor_id,
            ticket_id: uuid(ticket_id),
            item_id: normalized_item_id,
            idempotency_key: key,
            expected_version: version
          }
        rescue ArgumentError, TypeError
          raise Domain::Errors::RuleViolation.new(
            "invalid_request",
            "Preparation execution request is invalid"
          )
        end

        def uuid(value)
          canonical = value.to_s.downcase
          raise ArgumentError unless canonical.match?(Contracts::BranchReference::UUID_PATTERN)

          canonical
        end

        def fingerprint(input)
          Digest::SHA256.hexdigest(
            JSON.generate({ version: "after_four.preparation.#{operation_type}.v1", **input })
          )
        end

        def ensure_replay!(receipt, request_fingerprint)
          return if receipt.request_fingerprint == request_fingerprint

          raise Domain::Errors::RuleViolation.new(
            "idempotency_conflict",
            "Preparation execution key has different input"
          )
        end

        def apply(ticket, authorization, input, occurred_at)
          arguments = {
            actor_id: authorization.actor_id,
            expected_version: input.fetch(:expected_version),
            now: occurred_at
          }
          case operation
          when :item_start
            ticket.start_item(item_id: input.fetch(:item_id), **arguments)
          when :item_complete
            ticket.complete_item(item_id: input.fetch(:item_id), **arguments)
          when :ticket_complete
            ticket.complete(**arguments)
          end
        end

        def build_receipt(ticket, snapshot, authorization, input, request_fingerprint, occurred_at)
          Ports::ExecutionReceiptRepository::Receipt.new(
            brand_id: ticket.brand_id,
            branch_id: ticket.branch_id,
            ticket_id: ticket.id,
            item_id: input.fetch(:item_id),
            operation_type: operation_type,
            idempotency_key: input.fetch(:idempotency_key),
            request_fingerprint: request_fingerprint,
            result_ticket_version: ticket.lock_version,
            result_snapshot: snapshot,
            actor_id: authorization.actor_id,
            occurred_at: occurred_at
          )
        end

        def operation_type
          OPERATION_TYPES.fetch(operation)
        end
      end
    end
  end
end
