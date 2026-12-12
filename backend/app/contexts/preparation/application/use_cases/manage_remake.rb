module Preparation
  module Application
    module UseCases
      class ManageRemake
        def initialize(repository:, case_gateway:, clock: -> { Time.current })
          @repository = repository
          @case_gateway = case_gateway
          @clock = clock
        end

        def list(authorization:, order_id:, case_id:)
          ensure_authorized!(authorization, :read)
          operational_case!(authorization, order_id, case_id)
          repository.list(case_id: case_id, authorization: authorization)
        end

        def request(authorization:, order_id:, case_id:, item_id:, reason:, idempotency_key:)
          ensure_authorized!(authorization, :request)
          operational_case!(authorization, order_id, case_id)
          repository.request(
            case_id: case_id, order_id: order_id, item_id: item_id,
            reason: reason!(reason), idempotency_key: key!(idempotency_key),
            authorization: authorization, now: clock.call
          )
        end

        def approve(authorization:, order_id:, case_id:, remake_id:, idempotency_key:)
          ensure_authorized!(authorization, :approve)
          unless authorization.authority_kind == :owner
            raise Domain::Errors::RuleViolation.new("forbidden", "Owner remake approval is required")
          end
          operational_case!(authorization, order_id, case_id)
          repository.approve(
            remake_id: remake_id, case_id: case_id, idempotency_key: key!(idempotency_key),
            authorization: authorization, now: clock.call
          )
        end

        def queue(authorization:, order_id:, case_id:, remake_id:, idempotency_key:)
          ensure_authorized!(authorization, :queue)
          operational_case!(authorization, order_id, case_id)
          repository.queue(
            remake_id: remake_id, case_id: case_id, idempotency_key: key!(idempotency_key),
            authorization: authorization, now: clock.call
          )
        end

        def complete(authorization:, order_id:, case_id:, remake_id:, idempotency_key:)
          ensure_authorized!(authorization, :complete)
          operational_case!(authorization, order_id, case_id)
          repository.complete(
            remake_id: remake_id, case_id: case_id, idempotency_key: key!(idempotency_key),
            authorization: authorization, now: clock.call
          )
        end

        private

        attr_reader :repository, :case_gateway, :clock

        def operational_case!(authorization, order_id, case_id)
          result = case_gateway.find(
            organization_id: authorization.organization_id,
            branch_id: authorization.branch_id,
            order_id: order_id,
            case_id: case_id
          )
          return result if result && result.status == "executed"
          raise Domain::Errors::RuleViolation.new("resource_not_found", "Operational case was not found")
        end

        def ensure_authorized!(authorization, operation)
          return if Contracts::RemakeAuthorization.trusted?(authorization, operation: operation)
          raise Domain::Errors::RuleViolation.new("forbidden", "Remake authorization is required")
        end

        def reason!(value)
          text = value.to_s.strip
          return text if text.length.between?(1, 500)
          raise Domain::Errors::RuleViolation.new("reason_required", "A bounded remake reason is required")
        end

        def key!(value)
          return value if value.is_a?(String) && value.length.between?(16, 200) && value.match?(/\A[!-~]+\z/)
          raise Domain::Errors::RuleViolation.new("invalid_request", "Idempotency key is invalid")
        end
      end
    end
  end
end
