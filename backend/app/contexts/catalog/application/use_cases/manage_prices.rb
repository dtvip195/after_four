module Catalog
  module Application
    module UseCases
      class ManagePrices
        include AuthorizationGuard

        PUBLICATION_DECISION = "CATALOG_EXACT_PRICE_PUBLICATION_AUTHORITY"

        def initialize(repository:, publication_policy:, clock: -> { Time.current })
          @repository = repository
          @publication_policy = publication_policy
          @clock = clock
        end

        def create(authorization:, scope:, attributes:)
          require_authorization!(authorization, :price_create)
          repository.create_price(scope:, actor_id: authorization.actor_id, attributes:)
        end

        def update(authorization:, scope:, id:, attributes:, expected_version:)
          require_authorization!(authorization, :price_update)
          require_lifecycle!(repository.price_status(scope:, id:), :update)
          repository.update_price(scope:, id:, attributes:, expected_version:)
        end

        def submit(authorization:, scope:, id:, expected_version:)
          require_authorization!(authorization, :price_submit)
          require_lifecycle!(repository.price_status(scope:, id:), :submit)
          repository.submit_price(scope:, id:, expected_version:, at: clock.call)
        end

        def publish(authorization:, scope:, id:, expected_version:)
          require_authorization!(authorization, :price_publish)
          decision = publication_policy.evaluate(
            authorization:,
            scope:,
            price_version_id: id,
            evaluated_at: clock.call
          )
          unless decision.is_a?(Ports::PricePublicationPolicy::Result) && decision.allowed? &&
              decision.decision_reference.is_a?(String)
            raise Errors::PolicyDecisionRequired, PUBLICATION_DECISION
          end
          require_lifecycle!(repository.price_status(scope:, id:), :publish)

          repository.publish_price(
            scope:,
            id:,
            expected_version:,
            at: clock.call,
            publication_decision_reference: decision.decision_reference
          )
        end

        def cancel(authorization_resolver:, before_mutation:, scope:, id:, reason:, expected_version:)
          status = repository.price_status(scope:, id:)
          required_operation = status == "published" ? :price_cancel_published : :price_cancel
          authorization = authorization_resolver.resolve(operation: required_operation)
          require_authorization!(authorization, required_operation)
          normalized_reason = Domain::ValueObjects::ChangeReason.new(reason).to_s
          require_publication_authority!(authorization:, scope:, id:) if status == "published"
          require_lifecycle!(status, :cancel)
          before_mutation.call(operation: required_operation, authorization:)
          change = repository.cancel_price(
            scope:,
            id:,
            expected_version:,
            reason: normalized_reason,
            at: clock.call,
            operation: required_operation
          )
          Contracts::PriceCancellationResult.new(
            change:,
            authorization:,
            operation: required_operation
          )
        rescue ArgumentError => error
          raise Errors::ValidationFailed, { reason: [ error.message ] }
        end

        private

        attr_reader :repository, :publication_policy, :clock

        def require_lifecycle!(status, action)
          decision = Domain::Services::PriceLifecyclePolicy.evaluate(status:, action:)
          return if decision.allowed?

          raise Errors::ValidationFailed,
            { lifecycle_status: [ "does not permit #{action}" ] }
        end

        def require_publication_authority!(authorization:, scope:, id:)
          decision = publication_policy.evaluate(
            authorization:,
            scope:,
            price_version_id: id,
            evaluated_at: clock.call
          )
          return if decision.is_a?(Ports::PricePublicationPolicy::Result) && decision.allowed? &&
            decision.decision_reference.is_a?(String)

          raise Errors::PolicyDecisionRequired, PUBLICATION_DECISION
        end
      end
    end
  end
end
