module Catalog
  module Infrastructure
    module Adapters
      class ActiveRecordBranchOnboardingReadiness
        include BrandManagement::Application::Ports::CatalogReadiness

        def published?(brand_id:, branch_id:)
          Persistence::BranchMenuRecord.exists?(
            brand_id:,
            branch_id:,
            publication_status: "published"
          )
        end

        def availability_configured?(brand_id:, branch_id:)
          Persistence::BranchAssortmentRecord.exists?(
            brand_id:,
            branch_id:,
            included: true
          )
        end
      end
    end
  end
end
