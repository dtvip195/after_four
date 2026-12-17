module Orders
  module Application
    module UseCases
      class ManageOrderCancellation
        def initialize(
          repository:,
          financial_reader:,
          preparation_gateway:,
          cancellation_transition_boundary:,
          unit_of_work:,
          eligibility_policy: Domain::Policies::CancellationEligibilityPolicy.new,
          clock: -> { Time.current }
        )
          @repository = repository
          @financial_reader = financial_reader
          @preparation_gateway = preparation_gateway
          @cancellation_transition_boundary = cancellation_transition_boundary
          @unit_of_work = unit_of_work
          @eligibility_policy = eligibility_policy
          @clock = clock
        end

        def show(authorization:, order_id:, session_secret: nil)
          ensure_authorized!(authorization, :exception_read)
          canonical_order_id = uuid!(order_id)
          order = lock_order(authorization, canonical_order_id)
          financial = financial_reader.call(
            authorization:, order_id: canonical_order_id, session_secret:
          )
          preparation = preparation_gateway.snapshot(
            brand_id: authorization.brand_id,
            branch_id: authorization.branch_id,
            order_id: canonical_order_id,
            lock: false
          )
          decision = eligibility_policy.evaluate(
            order_status: order.fetch(:status),
            total_amount: order.fetch(:total_amount),
            financial_state: financial.state,
            preparation_state: preparation.state
          )
          {
            cancellation_case: repository.find(
              brand_id: authorization.brand_id,
              branch_id: authorization.branch_id,
              order_id: canonical_order_id
            ),
            eligibility: {
              cancellable: decision.allowed?,
              blocker: eligibility_blocker(decision)
            }.freeze
          }.freeze
        end

        def request(authorization:, order_id:, reason:, idempotency_key:, session_secret: nil)
          ensure_authorized!(authorization, :cancel_request)
          canonical_order_id = uuid!(order_id)
          normalized_reason = reason!(reason)
          normalized_idempotency_key = idempotency_key!(idempotency_key)
          replay = replay_request(
            authorization:,
            order_id: canonical_order_id,
            reason: normalized_reason,
            idempotency_key: normalized_idempotency_key
          )
          return replay if replay

          unit_of_work.call do
            order = lock_order(authorization, canonical_order_id)
            replay = replay_request(
              authorization:,
              order_id: canonical_order_id,
              reason: normalized_reason,
              idempotency_key: normalized_idempotency_key
            )
            return replay if replay

            financial = financial_reader.call(
              authorization:, order_id: order.fetch(:id), session_secret:
            )
            preparation = preparation_gateway.snapshot(
              brand_id: authorization.brand_id,
              branch_id: authorization.branch_id,
              order_id: order.fetch(:id),
              lock: true
            )
            ensure_cancellable!(order:, financial:, preparation:)
            context_id = cancellation_transition_boundary.open(
              authorization:, order_id: order.fetch(:id), case_id: nil,
              reason: normalized_reason, idempotency_key: normalized_idempotency_key,
              session_secret:
            )
            result = repository.request(
              order:, financial:, preparation:, reason: normalized_reason, authorization:,
              idempotency_key: normalized_idempotency_key, approval_required: false,
              now: clock.call
            )
            if result.fetch(:status) == "executed"
              preparation_gateway.apply(case_snapshot: result, authorization:, now: clock.call)
            end
            cancellation_transition_boundary.complete(context_id: context_id)
            result
          end
        end

        def approve(authorization:, order_id:, case_id:, idempotency_key:, session_secret: nil)
          ensure_authorized!(authorization, :cancel_approve)
          unit_of_work.call do
            order = lock_order(authorization, order_id)
            financial = financial_reader.call(
              authorization:, order_id: order.fetch(:id), session_secret:
            )
            preparation = preparation_gateway.snapshot(
              brand_id: authorization.brand_id,
              branch_id: authorization.branch_id,
              order_id: order.fetch(:id),
              lock: true
            )
            ensure_cancellable!(order:, financial:, preparation:)
            canonical_case_id = uuid!(case_id)
            normalized_idempotency_key = idempotency_key!(idempotency_key)
            current = repository.find(
              brand_id: authorization.brand_id,
              branch_id: authorization.branch_id,
              order_id: order.fetch(:id)
            )
            unless current && current.fetch(:id) == canonical_case_id
              raise Domain::Errors::RuleViolation.new("resource_not_found", "Cancellation case was not found")
            end
            context_id = cancellation_transition_boundary.open(
              authorization:, order_id: order.fetch(:id), case_id: canonical_case_id,
              reason: current.fetch(:reason), idempotency_key: normalized_idempotency_key,
              session_secret:
            )
            result = repository.approve(
              case_id: canonical_case_id, financial:, preparation:, authorization:,
              idempotency_key: normalized_idempotency_key, now: clock.call
            )
            preparation_gateway.apply(case_snapshot: result, authorization:, now: clock.call)
            cancellation_transition_boundary.complete(context_id: context_id)
            result
          end
        end

        def close(authorization:, order_id:, case_id:, idempotency_key:, session_secret: nil)
          ensure_authorized!(authorization, :exception_close)
          unit_of_work.call do
            order = lock_order(authorization, order_id)
            current = repository.find(
              brand_id: authorization.brand_id,
              branch_id: authorization.branch_id,
              order_id: order.fetch(:id)
            )
            unless current && current.fetch(:id) == uuid!(case_id)
              raise Domain::Errors::RuleViolation.new("resource_not_found", "Cancellation case was not found")
            end
            financial = financial_reader.call(
              authorization:, order_id: order.fetch(:id), session_secret:
            )
            blockers = financial.blockers.dup
            if current.fetch(:refund_required_amount) > financial.successful_refund_amount
              blockers << "refund_not_succeeded"
            end
            blockers.concat(preparation_gateway.blockers(case_id: current.fetch(:id)))
            repository.close(
              case_id: current.fetch(:id), blockers: blockers.uniq.sort, authorization:,
              idempotency_key: idempotency_key!(idempotency_key), now: clock.call
            )
          end
        end

        private

        attr_reader :repository, :financial_reader, :preparation_gateway,
          :cancellation_transition_boundary, :unit_of_work, :eligibility_policy, :clock

        def eligibility_blocker(decision)
          return nil if decision.allowed?
          return "financial_outcome_unknown" if decision.reason == :financial_reconciliation_required
          return "order_not_cancellable" if decision.reason == :empty_draft

          decision.reason.to_s
        end

        def ensure_cancellable!(order:, financial:, preparation:)
          decision = eligibility_policy.evaluate(
            order_status: order.fetch(:status),
            total_amount: order.fetch(:total_amount),
            financial_state: financial.state,
            preparation_state: preparation.state
          )
          return if decision.allowed?

          raise Domain::Errors::RuleViolation.new(
            decision.reason.to_s,
            "Order cancellation is not allowed for the current lifecycle evidence"
          )
        end

        def ensure_authorized!(authorization, operation = nil)
          return if Contracts::OperationalAuthorization.trusted?(authorization, operation: operation)

          raise Domain::Errors::RuleViolation.new("forbidden", "Operational authorization is required")
        end

        def lock_order(authorization, order_id)
          repository.lock_order(
            brand_id: authorization.brand_id,
            branch_id: authorization.branch_id,
            order_id: uuid!(order_id)
          )
        end

        def replay_request(authorization:, order_id:, reason:, idempotency_key:)
          repository.replay_request(
            brand_id: authorization.brand_id,
            branch_id: authorization.branch_id,
            order_id:,
            reason:,
            actor_id: authorization.actor_id,
            idempotency_key:
          )
        end

        def uuid!(value)
          canonical = value.to_s.downcase
          return canonical if canonical.match?(Domain::Aggregates::Order::UUID_FORMAT)

          raise Domain::Errors::RuleViolation.new("invalid_request", "Identifier is invalid")
        end

        def reason!(value)
          text = value.to_s.strip
          return text if text.length.between?(1, 500)

          raise Domain::Errors::RuleViolation.new("reason_required", "A bounded cancellation reason is required")
        end

        def idempotency_key!(value)
          return value if value.is_a?(String) && value.length.between?(16, 200) && value.match?(/\A[!-~]+\z/)

          raise Domain::Errors::RuleViolation.new("invalid_request", "Idempotency key is invalid")
        end
      end
    end
  end
end
