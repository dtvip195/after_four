module Catalog
  module Application
    module Queries
      class ReadAdministration
        include AuthorizationGuard

        def initialize(repository:)
          @repository = repository
        end

        def call(authorization:, scope:)
          require_authorization!(authorization, :catalog_read)
          repository.snapshot(scope:)
        end

        private

        attr_reader :repository
      end
    end
  end
end
