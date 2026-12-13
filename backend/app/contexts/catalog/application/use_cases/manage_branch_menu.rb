module Catalog
  module Application
    module UseCases
      class ManageBranchMenu
        include AuthorizationGuard

        def initialize(repository:, clock: -> { Time.current })
          @repository = repository
          @clock = clock
        end

        def upsert_assortment(authorization:, scope:, attributes:)
          require_authorization!(authorization, :assortment_upsert)
          repository.upsert_assortment(
            scope:,
            attributes:,
            menu_transition: Domain::Services::BranchMenuLifecyclePolicy.after_assortment_change
          )
        end

        def change_availability(authorization:, scope:, attributes:)
          require_authorization!(authorization, :availability_transition)
          repository.transition_availability(scope:, attributes:)
        end

        def publish_menu(authorization:, scope:, expected_version:)
          require_authorization!(authorization, :menu_publish)
          evaluated_at = clock.call
          completeness = Domain::Services::BranchMenuCommercialCompleteness.evaluate(
            entries: repository.branch_menu_commercial_facts(scope:, at: evaluated_at)
          )
          unless completeness.complete?
            raise Errors::ValidationFailed, { menu: [ "contains incomplete or unsellable Variants" ] }
          end

          repository.publish_menu(scope:, expected_version:, at: evaluated_at)
        end

        private

        attr_reader :repository, :clock
      end
    end
  end
end
