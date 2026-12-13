module Orders
  module Application
    module UseCases
      class ChangeTableReference
        include InputValidation

        Result = Data.define(:order, :replayed)

        def initialize(order_repository:, change_repository:, unit_of_work:, id_generator:, clock:)
          @order_repository = order_repository
          @change_repository = change_repository
          @unit_of_work = unit_of_work
          @id_generator = id_generator
          @clock = clock
        end

        def call(
          authorization:, order_id:, table_reference:, reason:, idempotency_key:, expected_version:
        )
          ensure_authorized!(authorization)
          key = require_idempotency_key!(idempotency_key)
          normalized_reason = normalize_reason(reason)
          existing = change_repository.find(branch_id: authorization.branch_id, idempotency_key: key)
          return replay(existing, authorization, order_id, table_reference, normalized_reason) if existing

          result = nil
          unit_of_work.call do
            order = order_repository.lock(order_id)
            ensure_scope!(authorization, order)
            normalized_reference = Domain::ValueObjects::TableReference.optional(table_reference)&.to_s
            previous = order.change_table_reference(
              reference: normalized_reference,
              expected_version: Integer(expected_version),
              now: clock.call
            )
            if previous && normalized_reason.nil?
              raise Domain::Errors::RuleViolation.new(
                "reason_required",
                "A reason is required when correcting or clearing a table reference"
              )
            end
            now = clock.call
            order_repository.save(order)
            change_repository.add(
              Ports::TableReferenceChangeRepository::Change.new(
                id: id_generator.call,
                organization_id: authorization.organization_id,
                branch_id: authorization.branch_id,
                order_id: order.id.to_s,
                previous_reference: previous,
                new_reference: normalized_reference,
                reason: normalized_reason,
                actor_id: authorization.actor_id,
                idempotency_key: key,
                occurred_at: now
              )
            )
            result = Result.new(order: order, replayed: false)
          end
          result
        rescue Ports::TableReferenceChangeRepository::DuplicateRequest
          existing = change_repository.find(branch_id: authorization.branch_id, idempotency_key: key)
          replay(existing, authorization, order_id, table_reference, normalized_reason)
        rescue ArgumentError, TypeError
          raise Domain::Errors::RuleViolation.new(
            "invalid_table_reference",
            "Table reference change is invalid"
          )
        end

        private

        attr_reader :order_repository, :change_repository, :unit_of_work, :id_generator, :clock

        def ensure_authorized!(authorization)
          return if Contracts::CommandAuthorization.trusted?(
            authorization, operation: :table_reference_change
          )

          raise Domain::Errors::RuleViolation.new("forbidden", "Trusted Order authorization is required")
        end

        def ensure_scope!(authorization, order)
          return if authorization.branch_id == order.branch_id

          raise Domain::Errors::RuleViolation.new("resource_not_found", "Order is outside authorized Branch")
        end

        def normalize_reason(reason)
          return nil if reason.nil? || reason.to_s.strip.empty?

          value = reason.to_s.strip.gsub(/\s+/, " ")
          raise ArgumentError if value.length > 500

          value
        end

        def replay(change, authorization, order_id, table_reference, reason)
          normalized = Domain::ValueObjects::TableReference.optional(table_reference)&.to_s
          unless change && change.order_id == order_id.to_s.downcase &&
              change.actor_id == authorization.actor_id && change.new_reference == normalized &&
              change.reason == reason
            raise Domain::Errors::RuleViolation.new(
              "idempotency_conflict",
              "Table reference key was already used with different input"
            )
          end
          order = order_repository.lock(change.order_id)
          ensure_scope!(authorization, order)
          Result.new(order: order, replayed: true)
        end
      end
    end
  end
end
