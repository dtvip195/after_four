module BrandManagement
  module Infrastructure
    module Persistence
      class ActiveRecordOwnerBrandDirectory
        include Application::Ports::OwnerBrandDirectory

        Branch = BranchRecord
        Brand = BrandRecord

        def list_branches(brand_id:)
          { branches: Branch.where(brand_id:).order(:name).map { |branch| snapshot(branch) } }
        end

        def dashboard_summary(brand_id:)
          brand = Brand.find_by(id: brand_id)
          return unless brand

          scope = Branch.where(brand_id:)
          status_counts = scope.group(:platform_status).count
          {
            brand: {
              id: brand.id,
              name: brand.name,
              slug: brand.slug,
              status: brand.platform_status
            },
            branches: {
              total: status_counts.values.sum,
              active: status_counts.fetch("active", 0),
              suspended: status_counts.fetch("suspended", 0),
              closed: status_counts.fetch("closed", 0),
              items: scope.order(:name).limit(12).map { |branch| snapshot(branch) }
            }
          }
        end

        def lock_brand(brand_id:)
          Brand.lock.find(brand_id)
          true
        rescue ActiveRecord::RecordNotFound
          false
        end

        def create_branch(brand_id:, name:, timezone_name:)
          branch = Branch.create!(
            brand_id:,
            name:,
            timezone_name:,
            platform_status: "suspended"
          )
          { branch: snapshot(branch) }
        end

        def transition_branch(brand_id:, id:, status:, expected_version: nil)
          branch = Branch.lock.find_by(id:, brand_id:)
          return unless branch
          return :stale if expected_version && branch.lock_version != expected_version
          return :invalid_transition unless Domain::Policies::DirectoryLifecyclePolicy.new.transition_allowed?(
            from: branch.platform_status, to: status
          )

          branch.update!(platform_status: status)
          { branch: snapshot(branch) }
        end

        def update_branch(brand_id:, id:, name:, timezone_name:, expected_version:)
          branch = Branch.lock.find_by(id:, brand_id:)
          return unless branch
          return :stale if branch.lock_version != expected_version

          branch.update!(name:, timezone_name:)
          { branch: snapshot(branch) }
        end

        private

        def snapshot(branch)
          {
            id: branch.id,
            brand_id: branch.brand_id,
            name: branch.name,
            timezone_name: branch.timezone_name,
            status: branch.platform_status,
            version: branch.lock_version,
            created_at: branch.created_at,
            updated_at: branch.updated_at
          }
        end
      end
    end
  end
end
