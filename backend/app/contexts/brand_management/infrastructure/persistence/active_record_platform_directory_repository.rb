module BrandManagement
  module Infrastructure
    module Persistence
      class ActiveRecordPlatformDirectoryRepository
        include Application::Ports::PlatformDirectoryRepository

        Snapshot = Application::Contracts::PlatformDirectorySnapshot

        def counts
          { brands: BrandRecord.count, branches: BranchRecord.count }.freeze
        end

        def counts_for_brands(brand_ids:)
          {
            brands: BrandRecord.where(id: brand_ids).count,
            branches: BranchRecord.where(brand_id: brand_ids).count,
            brand_ids: BrandRecord.where(id: brand_ids).order(:id).pluck(:id)
          }.freeze
        end

        def list_brands(query: nil, status: nil, limit: 200)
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
          scope.find_by(id:)&.then { |record| brand_snapshot(record) }
        end

        def find_brand_by_identifier(identifier:, active_only: false, lock: false)
          scope = lock ? BrandRecord.lock : BrandRecord
          scope = scope.where(platform_status: "active") if active_only
          record = if identifier.match?(Application::Contracts::BrandReference::UUID_PATTERN)
            scope.find_by(id: identifier)
          else
            scope.find_by("lower(slug) = ?", identifier.downcase)
          end
          record && brand_snapshot(record)
        end

        def find_branch(id:, lock: false)
          scope = lock ? BranchRecord.lock : BranchRecord
          scope.find_by(id:)&.then { |record| branch_snapshot(record) }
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

        def list_branches(brand_id: nil, limit: 500)
          scope = BranchRecord.order(:name, :id)
          scope = scope.where(brand_id:) if brand_id
          scope.limit(limit).map { |record| branch_snapshot(record) }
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

        def all_brand_ids = BrandRecord.order(:id).pluck(:id)

        def branch_in_scope?(brand_id:, branch_id: nil, active_only: true, lock: false)
          return active_brand_ids(ids: [ brand_id ]).any? unless branch_id

          scope = lock ? BranchRecord.lock : BranchRecord
          scope = scope.where(id: branch_id, brand_id:)
          scope = scope.where(platform_status: "active") if active_only
          scope.exists?
        end

        def active_branch_in_brand?(branch_id:, brand_id:)
          BranchRecord.exists?(id: branch_id, brand_id:, platform_status: "active")
        end

        private

        def brand_snapshot(record)
          Snapshot::Brand.new(
            id: record.id,
            name: record.name,
            slug: record.slug,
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
