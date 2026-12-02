module Catalog
  module Application
    module Contracts
      class ListBranchActiveCatalogResult
        STATUSES = %i[found not_found invalid inconsistent unavailable].freeze
        attr_reader :status, :brand_id, :page, :failure_reference

        class << self
          def found(brand_reference:, page:)
            raise ArgumentError unless brand_reference.instance_of?(BrandReference)
            raise ArgumentError unless page.instance_of?(BrandActiveCatalogPage)

            new(status: :found, brand_id: brand_reference.value, page: page)
          end

          def not_found = new(status: :not_found)
          def invalid = new(status: :invalid)
          def inconsistent = new(status: :inconsistent)

          def unavailable(reference)
            raise ArgumentError unless reference.instance_of?(SafeFailureReference)

            new(status: :unavailable, failure_reference: reference)
          end
        end

        STATUSES.each { |candidate| define_method("#{candidate}?") { status == candidate } }

        private

        def initialize(status:, brand_id: nil, page: nil, failure_reference: nil)
          @status = status
          @brand_id = brand_id&.dup&.freeze
          @page = page
          @failure_reference = failure_reference
          freeze
        end
      end
    end
  end
end
