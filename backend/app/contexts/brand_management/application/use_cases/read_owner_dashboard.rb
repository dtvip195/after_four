module BrandManagement
  module Application
    module UseCases
      class ReadOwnerDashboard
        Result = Contracts::OwnerBrandManagementResult

        def initialize(brand_directory:, workforce_directory:, permission_directory:)
          @brand_directory = brand_directory
          @workforce_directory = workforce_directory
          @permission_directory = permission_directory
        end

        def call(context:)
          return Result.failure("authentication_required") unless
            Contracts::TrustedOwnerScope.trusted?(context)

          input = { operation: :dashboard_summary, owner_identity_id: context.owner_identity_id,
                    brand_id: context.brand_id, input: {} }
          brand = brand_directory.dashboard_summary(brand_id: context.brand_id)
          workforce = workforce_directory.call(**input)
          permissions = permission_directory.call(**input)
          return Result.failure("dashboard_unavailable") unless brand && workforce && permissions

          Result.success(brand.merge(workforce).merge(permissions))
        end

        private

        attr_reader :brand_directory, :workforce_directory, :permission_directory
      end
    end
  end
end
