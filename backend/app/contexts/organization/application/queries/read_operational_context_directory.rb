module Organization
  module Application
    module Queries
      class ReadOperationalContextDirectory
        Result = Contracts::ReadOperationalContextDirectoryResult
        Reader = Ports::OperationalContextDirectoryReader

        def initialize(reader:)
          @reader = reader
        end

        def call(organization_reference:)
          return Result.invalid unless organization_reference.instance_of?(Contracts::OrganizationReference)

          read_result = @reader.read(organization_reference:)
          return Result.inconsistent unless read_result.instance_of?(Reader::Result)
          return Result.not_found if read_result.not_found?
          return Result.inconsistent if read_result.inconsistent?
          return Result.unavailable(read_result.failure_reference) if read_result.unavailable?
          return Result.inconsistent unless valid_facts?(read_result)

          Result.found(
            Contracts::OperationalContextDirectory.new(
              id: organization_reference.value,
              name: read_result.organization_name,
              brands: read_result.brands.map do |brand|
                Contracts::OperationalContextBrand.new(
                  id: brand.id,
                  name: brand.name,
                  branches: brand.branches.map do |branch|
                    Contracts::OperationalContextBranch.new(**branch.to_h)
                  end
                )
              end
            )
          )
        rescue StandardError, NotImplementedError
          raise Errors::UnexpectedFailure, Errors::UnexpectedFailure::MESSAGE, [], cause: nil
        end

        private

        def valid_facts?(result)
          result.organization_name.is_a?(String) && !result.organization_name.empty? &&
            result.brands.is_a?(Array) && result.brands.all? do |brand|
              brand.instance_of?(Reader::BrandFact) && brand.branches.all? do |branch|
                branch.instance_of?(Reader::BranchFact)
              end
            end
        end
      end
    end
  end
end
