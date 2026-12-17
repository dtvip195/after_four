module AccessControl
  module Application
    module UseCases
      class ProvisionDefaultRoles
        UUID_PATTERN = /\A[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}\z/i

        def initialize(repository:)
          @repository = repository
        end

        def call(brand_id:, created_by_platform_root_identity_id:)
          validate_identifier!(brand_id)
          validate_identifier!(created_by_platform_root_identity_id)

          repository.provision(
            brand_id:,
            created_by_platform_root_identity_id:,
            roles: Domain::RoleCatalogue.default_roles
          )
        end

        private

        attr_reader :repository

        def validate_identifier!(value)
          raise ArgumentError, "invalid identifier" unless value.is_a?(String) && value.match?(UUID_PATTERN)
        end
      end
    end
  end
end
