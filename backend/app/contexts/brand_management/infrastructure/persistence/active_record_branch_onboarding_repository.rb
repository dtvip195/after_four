module BrandManagement
  module Infrastructure
    module Persistence
      class ActiveRecordBranchOnboardingRepository
        include Application::Ports::BranchOnboardingRepository

        Profile = Application::Contracts::BranchOnboardingProfile
        Record = BranchOperationalProfileRecord

        def create(**attributes)
          snapshot(Record.create!(attributes))
        end

        def list(brand_id:)
          Record.where(brand_id:).order(:created_at, :id).map { |record| snapshot(record) }
        end

        def find(branch_id:, brand_id:, lock: false)
          scope = lock ? Record.lock : Record
          scope.find_by(branch_id:, brand_id:)&.then { |record| snapshot(record) }
        end

        def update(id:, expected_version:, attributes:)
          record = Record.lock.find(id)
          raise ArgumentError, "Branch onboarding profile changed" unless
            record.lock_version == expected_version

          record.update!(attributes)
          snapshot(record)
        end

        private

        def snapshot(record)
          Profile.new(
            id: record.id,
            branch_id: record.branch_id,
            brand_id: record.brand_id,
            onboarding_status: record.onboarding_status,
            prerequisites: record.prerequisites,
            operational_settings: record.operational_settings,
            activated_at: record.activated_at,
            suspended_at: record.suspended_at,
            lock_version: record.lock_version
          )
        end
      end
    end
  end
end
