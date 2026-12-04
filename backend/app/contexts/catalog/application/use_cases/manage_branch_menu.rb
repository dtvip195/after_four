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
          repository.upsert_assortment(scope:, attributes:)
        end

        def publish_menu(authorization:, scope:, expected_version:)
          require_authorization!(authorization, :menu_publish)
          repository.publish_menu(scope:, expected_version:, at: clock.call)
        end

        private

        attr_reader :repository, :clock
      end
    end
  end
end
