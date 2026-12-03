require "securerandom"

module Organization
  module Infrastructure
    module Persistence
      class ActiveRecordOperationalContextDirectoryReader
        include Application::Ports::OperationalContextDirectoryReader

        Port = Application::Ports::OperationalContextDirectoryReader
        MAX_BRANDS = 100
        MAX_BRANCHES = 500

        def initialize(failure_reference_generator: -> { SecureRandom.uuid })
          @failure_reference_generator = failure_reference_generator
        end

        def read(organization_reference:)
          unless organization_reference.instance_of?(Application::Contracts::OrganizationReference)
            raise ArgumentError, "organization_reference must be typed"
          end

          organization = OrganizationRecord.find_by(id: organization_reference.value)
          return Port::Result.not_found unless organization

          brands = BrandRecord.where(organization_id: organization.id).order(:name, :id).limit(MAX_BRANDS + 1).to_a
          return Port::Result.inconsistent if brands.length > MAX_BRANDS

          branches = BranchRecord.where(brand_id: brands.map(&:id)).order(:name, :id).limit(MAX_BRANCHES + 1).to_a
          return Port::Result.inconsistent if branches.length > MAX_BRANCHES
          branches_by_brand = branches.group_by(&:brand_id)
          Port::Result.found(
            organization_name: organization.name,
            brands: brands.map do |brand|
              Port::BrandFact.new(
                id: brand.id,
                name: brand.name,
                branches: branches_by_brand.fetch(brand.id, []).map do |branch|
                  Port::BranchFact.new(
                    id: branch.id,
                    name: branch.name,
                    timezone_name: branch.timezone_name
                  )
                end
              )
            end
          )
        rescue ActiveRecord::ConnectionTimeoutError,
          ActiveRecord::ConnectionFailed,
          ActiveRecord::AdapterTimeout,
          ActiveRecord::StatementTimeout
          Port::Result.unavailable(
            Application::Contracts::SafeFailureReference.new(@failure_reference_generator.call)
          )
        end
      end
    end
  end
end
