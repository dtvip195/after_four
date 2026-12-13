module Organization
  module Infrastructure
    module Persistence
      class ActiveRecordPlatformDirectoryRepository
        include Application::Ports::PlatformDirectoryRepository

        Snapshot = Application::Contracts::PlatformDirectorySnapshot

        def counts
          {
            brands: BrandRecord.count,
            organizations: OrganizationRecord.count,
            branches: BranchRecord.count
          }.freeze
        end

        def counts_for_brands(brand_ids:)
          organization_scope = OrganizationRecord.where(brand_id: brand_ids)
          {
            brands: BrandRecord.where(id: brand_ids).count,
            organizations: organization_scope.count,
            branches: BranchRecord.where(brand_id: brand_ids).count,
            organization_ids: organization_scope.order(:id).pluck(:id)
          }.freeze
        end

        def list_brands(query:, status:, limit:)
          scope = BrandRecord.order(:name, :id)
          scope = scope.where(platform_status: status) if status
          if query.present?
            escaped = ActiveRecord::Base.sanitize_sql_like(query)
            scope = scope.where("name ILIKE :query OR slug ILIKE :query", query: "%#{escaped}%")
          end
          scope.limit(limit).map { |record| brand_snapshot(record) }
        end

        def find_brand(id:, lock: false)
          scope = lock ? BrandRecord.lock : BrandRecord
          record = scope.find_by(id:)
          record && brand_snapshot(record)
        end

        def find_organization(id:, lock: false)
          scope = lock ? OrganizationRecord.lock : OrganizationRecord
          record = scope.find_by(id:)
          record && organization_snapshot(record)
        end

        def find_branch(id:, lock: false)
          scope = lock ? BranchRecord.lock : BranchRecord
          record = scope.find_by(id:)
          record && branch_snapshot(record)
        end

        def create_brand(id:, organization_id:, name:, slug:, organization_name:)
          brand = BrandRecord.new(
            id:,
            organization_id:,
            name:,
            slug:,
            platform_status: "active"
          )
          brand.save!(validate: false)
          OrganizationRecord.create!(
            id: organization_id,
            brand_id: id,
            name: organization_name,
            platform_status: "active"
          )
          brand_snapshot(brand.reload)
        end

        def update_brand(id:, attributes:)
          record = BrandRecord.lock.find(id)
          record.update!(attributes)
          brand_snapshot(record)
        end

        def transition_brand(id:, status:)
          record = BrandRecord.lock.find(id)
          record.update!(platform_status: status)
          brand_snapshot(record)
        end

        def list_organizations(brand_id:, limit:)
          scope = OrganizationRecord.order(:name, :id)
          scope = scope.where(brand_id:) if brand_id
          scope.limit(limit).map { |record| organization_snapshot(record) }
        end

        def create_organization(brand_id:, name:)
          organization_snapshot(OrganizationRecord.create!(
            brand_id:,
            name:,
            platform_status: "active"
          ))
        end

        def transition_organization(id:, status:)
          record = OrganizationRecord.lock.find(id)
          record.update!(platform_status: status)
          organization_snapshot(record)
        end

        def list_branches(brand_id:, organization_id:, limit:)
          scope = BranchRecord.order(:name, :id)
          scope = scope.where(brand_id:) if brand_id
          scope = scope.where(organization_id:) if organization_id
          scope.limit(limit).map { |record| branch_snapshot(record) }
        end

        def create_branch(brand_id:, organization_id:, name:, timezone_name:, status: "active")
          branch_snapshot(BranchRecord.create!(
            brand_id:,
            organization_id:,
            name:,
            timezone_name:,
            platform_status: status
          ))
        end

        def transition_branch(id:, status:)
          record = BranchRecord.lock.find(id)
          record.update!(platform_status: status)
          branch_snapshot(record)
        end

        def active_brand_ids(ids: nil)
          scope = BrandRecord.where(platform_status: "active")
          scope = scope.where(id: ids) if ids
          scope.order(:id).pluck(:id)
        end

        def organization_ids(brand_id:)
          OrganizationRecord.where(brand_id:).order(:id).pluck(:id)
        end

        def all_organization_ids
          OrganizationRecord.order(:id).pluck(:id)
        end

        def branch_in_scope?(brand_id:, organization_id:, branch_id:, active_only:, lock:)
          if branch_id
            scope = lock ? BranchRecord.lock : BranchRecord
            scope = scope.where(id: branch_id, brand_id:, organization_id:)
            scope = scope.where(platform_status: "active") if active_only
            scope.exists?
          else
            scope = lock ? OrganizationRecord.lock : OrganizationRecord
            scope = scope.where(id: organization_id, brand_id:)
            scope = scope.where(platform_status: "active") if active_only
            scope.exists?
          end
        end

        def active_branch_in_organization?(branch_id:, organization_id:)
          BranchRecord.exists?(
            id: branch_id,
            organization_id: organization_id,
            platform_status: "active"
          )
        end

        private

        def brand_snapshot(record)
          Snapshot::Brand.new(
            id: record.id,
            name: record.name,
            slug: record.slug,
            status: record.platform_status,
            compatibility_anchor_organization_id: record.organization_id,
            organization_count: record.organizations.count,
            branch_count: record.branches.count,
            created_at: record.created_at,
            updated_at: record.updated_at
          )
        end

        def organization_snapshot(record)
          Snapshot::Organization.new(
            id: record.id,
            brand_id: record.brand_id,
            name: record.name,
            status: record.platform_status,
            branch_count: record.branches.count,
            created_at: record.created_at,
            updated_at: record.updated_at
          )
        end

        def branch_snapshot(record)
          Snapshot::Branch.new(
            id: record.id,
            brand_id: record.brand_id,
            organization_id: record.organization_id,
            name: record.name,
            timezone_name: record.timezone_name,
            status: record.platform_status,
            created_at: record.created_at,
            updated_at: record.updated_at
          )
        end
      end
    end
  end
end
