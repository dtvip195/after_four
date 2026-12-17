require "securerandom"

module BrandManagement
  module Infrastructure
    module Persistence
      class ActiveRecordOperationalContextDirectoryReader
        include Application::Ports::OperationalContextDirectoryReader

        Port = Application::Ports::OperationalContextDirectoryReader
        MAX_BRANCHES = 500

        def initialize(failure_reference_generator: -> { SecureRandom.uuid })
          @failure_reference_generator = failure_reference_generator
        end

        def read(brand_reference:)
          unless brand_reference.instance_of?(Application::Contracts::BrandReference)
            raise ArgumentError, "brand_reference must be typed"
          end

          brand = BrandRecord.find_by(id: brand_reference.value)
          return Port::Result.not_found unless brand

          branches = BranchRecord.where(brand_id: brand.id, platform_status: "active")
            .order(:name, :id).limit(MAX_BRANCHES + 1).to_a
          return Port::Result.inconsistent if branches.length > MAX_BRANCHES
          Port::Result.found(
            brand_name: brand.name,
            brands: [
              Port::BrandFact.new(
                id: brand.id,
                name: brand.name,
                branches: branches.map do |branch|
                  Port::BranchFact.new(
                    id: branch.id,
                    name: branch.name,
                    timezone_name: branch.timezone_name
                  )
                end
              )
            ]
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
