module Identity
  module Application
    module UseCases
      class TransitionalBusinessAuthorization
        def initialize(brand_authorization:, legacy_authorization:)
          @brand_authorization = brand_authorization
          @legacy_authorization = legacy_authorization
        end

        def call(context:, request:)
          if target_permission_context?(context)
            brand_authorization.call(context:, request:)
          else
            legacy_authorization.call(context:, request:)
          end
        end

        private

        attr_reader :brand_authorization, :legacy_authorization

        def target_permission_context?(context)
          Contracts::TrustedAuthorizationContext.trusted?(context) &&
            context.brand_id && context.workforce_branch_membership_id
        end
      end
    end
  end
end
