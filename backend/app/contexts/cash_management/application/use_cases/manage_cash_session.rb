module CashManagement
  module Application
    module UseCases
      class ManageCashSession
        MAXIMUM_MONEY_AMOUNT = 9_223_372_036_854_775_807

        def initialize(repository:, operating_day_resolver:, clock: -> { Time.current })
          @repository = repository
          @operating_day_resolver = operating_day_resolver
          @clock = clock
        end

        def current(authorization:)
          authorize!(authorization, :read)
          repository.current(
            organization_id: authorization.organization_id,
            branch_id: authorization.branch_id
          )
        end

        def open(authorization:, opening_amount:, reason:, idempotency_key:)
          authorize!(authorization, :open)
          repository.open(
            authorization: authorization,
            operating_day: operating_day_resolver.call(
              organization_id: authorization.organization_id,
              branch_id: authorization.branch_id,
              at: clock.call
            ),
            opening_amount: integer_money!(opening_amount),
            reason: reason,
            idempotency_key: idempotency_key!(idempotency_key),
            now: clock.call
          )
        end

        def count(authorization:, actual_amount:, reason:, idempotency_key:)
          authorize!(authorization, :count)
          repository.count(
            authorization: authorization,
            actual_amount: integer_money!(actual_amount),
            reason: reason,
            idempotency_key: idempotency_key!(idempotency_key),
            now: clock.call
          )
        end

        def close(authorization:, idempotency_key:)
          authorize!(authorization, :close)
          unless %i[owner branch_manager].include?(authorization.authority_kind)
            raise Domain::Errors::RuleViolation.new("forbidden", "Cash Session close authority is required")
          end
          repository.close(
            authorization: authorization,
            idempotency_key: idempotency_key!(idempotency_key),
            now: clock.call
          )
        end

        def force_close(authorization:, actual_amount:, reason:, idempotency_key:)
          authorize!(authorization, :force_close)
          unless authorization.authority_kind == :owner
            raise Domain::Errors::RuleViolation.new("forbidden", "Owner forced-close authority is required")
          end
          repository.force_close(
            authorization: authorization,
            actual_amount: integer_money!(actual_amount),
            reason: bounded_text!(reason, code: "cash_variance_reason_required"),
            idempotency_key: idempotency_key!(idempotency_key),
            now: clock.call
          )
        end

        def dispose(authorization:, classification:, reason:, idempotency_key:)
          authorize!(authorization, :dispose)
          unless authorization.authority_kind == :owner
            raise Domain::Errors::RuleViolation.new("forbidden", "Owner disposition is required")
          end
          repository.dispose(
            authorization: authorization,
            classification: classification,
            reason: reason,
            idempotency_key: idempotency_key!(idempotency_key),
            now: clock.call
          )
        end

        def request_handover(
          authorization:, incoming_actor_id:, actual_amount:, reason:, idempotency_key:
        )
          authorize!(authorization, :handover_request)
          repository.request_handover(
            authorization: authorization,
            incoming_actor_id: incoming_actor_id,
            actual_amount: integer_money!(actual_amount),
            reason: reason,
            idempotency_key: idempotency_key!(idempotency_key),
            now: clock.call
          )
        end

        def accept_handover(authorization:, handover_id:, idempotency_key:)
          authorize!(authorization, :handover_accept)
          repository.accept_handover(
            authorization: authorization,
            handover_id: handover_id,
            idempotency_key: idempotency_key!(idempotency_key),
            now: clock.call
          )
        end

        def authorize_movement(
          authorization:, movement_type:, direction:, amount:, source_classification:, reason:,
          evidence_digest:, discrepancy_id:, idempotency_key:
        )
          authorize!(authorization, :authorize_movement)
          unless authorization.authority_kind == :owner
            raise Domain::Errors::RuleViolation.new("forbidden", "Owner movement authorization is required")
          end
          repository.authorize_movement(
            authorization: authorization,
            movement_type: movement_type,
            direction: direction,
            amount: positive_money!(amount),
            source_classification: bounded_text!(source_classification, code: "invalid_request", maximum: 64),
            reason: bounded_text!(reason, code: "invalid_request"),
            evidence_digest: digest!(evidence_digest),
            discrepancy_id: discrepancy_id,
            idempotency_key: idempotency_key!(idempotency_key),
            now: clock.call
          )
        end

        def execute_movement(authorization:, authorization_id:, evidence_digest:, idempotency_key:)
          authorize!(authorization, :execute_movement)
          repository.execute_movement(
            authorization: authorization,
            authorization_id: authorization_id,
            evidence_digest: digest!(evidence_digest),
            idempotency_key: idempotency_key!(idempotency_key),
            now: clock.call
          )
        end

        private

        attr_reader :repository, :operating_day_resolver, :clock

        def authorize!(authorization, operation)
          return if Contracts::CommandAuthorization.trusted?(authorization, operation: operation)

          raise Domain::Errors::RuleViolation.new("forbidden", "Cash operation is not authorized")
        end

        def integer_money!(value)
          amount = canonical_integer(value)
          return amount if amount && amount.between?(0, MAXIMUM_MONEY_AMOUNT)

          raise Domain::Errors::RuleViolation.new("cash_amount_invalid", "Cash amount must be nonnegative")
        end

        def positive_money!(value)
          amount = canonical_integer(value)
          return amount if amount && amount.between?(1, MAXIMUM_MONEY_AMOUNT)

          raise Domain::Errors::RuleViolation.new("cash_amount_invalid", "Cash amount must be positive")
        end

        def canonical_integer(value)
          return value if value.is_a?(Integer)
          return Integer(value, 10) if value.is_a?(String) && value.match?(/\A(?:0|[1-9]\d*)\z/)

          nil
        rescue ArgumentError
          nil
        end

        def bounded_text!(value, code:, maximum: 500)
          text = value.to_s.strip
          return text if text.length.between?(1, maximum)

          raise Domain::Errors::RuleViolation.new(code, "A bounded value is required")
        end

        def digest!(value)
          return value if value.is_a?(String) && value.match?(/\A[0-9a-f]{64}\z/)

          raise Domain::Errors::RuleViolation.new("invalid_request", "Evidence digest is invalid")
        end

        def idempotency_key!(value)
          if value.is_a?(String) && value.length.between?(16, 200) && value.match?(/\A[!-~]+\z/)
            return value
          end

          raise Domain::Errors::RuleViolation.new("invalid_request", "Idempotency key is invalid")
        end
      end
    end
  end
end
