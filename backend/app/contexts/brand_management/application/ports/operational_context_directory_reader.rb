module BrandManagement
  module Application
    module Ports
      module OperationalContextDirectoryReader
        BranchFact = Data.define(:id, :name, :timezone_name)
        BrandFact = Data.define(:id, :name, :branches) do
          def initialize(branches:, **attributes)
            super(branches: branches.dup.freeze, **attributes)
          end
        end

        class Result
          STATUSES = %i[found not_found inconsistent unavailable].freeze

          attr_reader :status, :brand_name, :brands, :failure_reference

          class << self
            def found(brand_name:, brands:)
              new(status: :found, brand_name:, brands: brands.dup.freeze)
            end
            def not_found = new(status: :not_found)
            def inconsistent = new(status: :inconsistent)
            def unavailable(reference) = new(status: :unavailable, failure_reference: reference)
          end

          STATUSES.each { |candidate| define_method("#{candidate}?") { status == candidate } }

          private

          def initialize(status:, brand_name: nil, brands: nil, failure_reference: nil)
            @status = status
            @brand_name = brand_name
            @brands = brands
            @failure_reference = failure_reference
            freeze
          end
        end

        def read(**) = raise NotImplementedError
      end
    end
  end
end
