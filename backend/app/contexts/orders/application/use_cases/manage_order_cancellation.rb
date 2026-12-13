module Orders
  module Application
    module UseCases
      class ManageOrderCancellation
        def initialize(repository:, financial_reader:, preparation_gateway:, unit_of_work:, clock: -> { Time.current })
          @repository = repository
          @financial_reader = financial_reader
          @preparation_gateway = preparation_gateway
          @unit_of_work = unit_of_work
          @clock = clock
        end

        def show(authorization:, order_id:)
          ensure_authorized!(authorization, :exception_read)
          repository.find(
            organization_id: authorization.organization_id,
            branch_id: authorization.branch_id,
            order_id: uuid!(order_id)
          )
        end

        def request(authorization:, order_id:, reason:, idempotency_key:)
          ensure_authorized!(authorization, :cancel_request)
          unit_of_work.call do
            order = lock_order(authorization, order_id)
            financial = financial_reader.call(
              organization_id: authorization.organization_id,
              branch_id: authorization.branch_id,
              order_id: order.fetch(:id)
            )
            preparation = preparation_gateway.snapshot(
              organization_id: authorization.organization_id,
              branch_id: authorization.branch_id,
              order_id: order.fetch(:id),
              lock: true
            )
            owner_required = %w[in_progress completed].include?(preparation.state)
            result = repository.request(
              order:, financial:, preparation:, reason: reason!(reason), authorization:,
              idempotency_key: idempotency_key!(idempotency_key), owner_required:, now: clock.call
            )
            if result.fetch(:status) == "executed"
              preparation_gateway.apply(case_snapshot: result, authorization:, now: clock.call)
            end
            result
          end
        end

        def approve(authorization:, order_id:, case_id:, idempotency_key:)
          ensure_authorized!(authorization, :cancel_approve)
          unless authorization.authority_kind == :owner
            raise Domain::Errors::RuleViolation.new("forbidden", "Owner cancellation approval is required")
          end
          unit_of_work.call do
            order = lock_order(authorization, order_id)
            financial = financial_reader.call(
              organization_id: authorization.organization_id,
              branch_id: authorization.branch_id,
              order_id: order.fetch(:id)
            )
            preparation = preparation_gateway.snapshot(
              organization_id: authorization.organization_id,
              branch_id: authorization.branch_id,
              order_id: order.fetch(:id),
              lock: true
            )
            result = repository.approve(
              case_id: uuid!(case_id), financial:, preparation:, authorization:,
              idempotency_key: idempotency_key!(idempotency_key), now: clock.call
            )
            preparation_gateway.apply(case_snapshot: result, authorization:, now: clock.call)
            result
          end
        end

        def close(authorization:, order_id:, case_id:, idempotency_key:)
          ensure_authorized!(authorization, :exception_close)
          unless %i[owner branch_manager].include?(authorization.authority_kind)
            raise Domain::Errors::RuleViolation.new("forbidden", "Manager case-close authority is required")
          end
          unit_of_work.call do
            order = lock_order(authorization, order_id)
            current = repository.find(
              organization_id: authorization.organization_id,
              branch_id: authorization.branch_id,
              order_id: order.fetch(:id)
            )
            unless current && current.fetch(:id) == uuid!(case_id)
              raise Domain::Errors::RuleViolation.new("resource_not_found", "Cancellation case was not found")
            end
            financial = financial_reader.call(
              organization_id: authorization.organization_id,
              branch_id: authorization.branch_id,
              order_id: order.fetch(:id)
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

        attr_reader :repository, :financial_reader, :preparation_gateway, :unit_of_work, :clock

        def ensure_authorized!(authorization, operation = nil)
          return if Contracts::OperationalAuthorization.trusted?(authorization, operation: operation)

          raise Domain::Errors::RuleViolation.new("forbidden", "Operational authorization is required")
        end

        def lock_order(authorization, order_id)
          repository.lock_order(
            organization_id: authorization.organization_id,
            branch_id: authorization.branch_id,
            order_id: uuid!(order_id)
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
