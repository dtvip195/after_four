module BrandManagement
  module Infrastructure
    module Persistence
      class ActiveRecordAccessControlDirectory
        include Application::Ports::AccessControlDirectory

        def branches(brand_id:)
          BranchRecord.where(brand_id:).includes(:brand).order(:name, :id)
            .map { |branch| snapshot(branch) }.freeze
        end

        def branch(brand_id:, branch_id:)
          record = BranchRecord.find_by(id: branch_id, brand_id:)
          record && snapshot(record)
        end

        def synchronize_brand(brand_id:, &block)
          BrandRecord.transaction do
            BrandRecord.lock.find(brand_id)
            yield
          end
        end

        private

        def snapshot(branch)
          {
            id: branch.id.to_s,
            brand_id: branch.brand_id.to_s,
            name: branch.name,
            timezone_name: branch.timezone_name,
            brand_name: branch.brand.name,
            status: branch.platform_status
          }.freeze
        end
      end
    end
  end
end
