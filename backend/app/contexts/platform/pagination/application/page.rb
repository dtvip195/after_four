module Platform
  module Pagination
    module Application
      class Page
        attr_reader :items, :page, :per_page, :total_count, :total_pages

        def initialize(items:, page:, per_page:, total_count:, total_pages:)
          validate_integer(page, minimum: 1)
          validate_integer(per_page, minimum: 1)
          validate_integer(total_count, minimum: 0)
          validate_integer(total_pages, minimum: 0)
          raise ArgumentError, "items must be an Array" unless items.is_a?(Array)
          raise ArgumentError, "items exceed page size" if items.length > per_page
          raise ArgumentError, "items exceed total count" if items.length > total_count

          expected_total_pages = (total_count + per_page - 1) / per_page
          raise ArgumentError, "total_pages is inconsistent" unless total_pages == expected_total_pages
          @items = items.dup.freeze
          @page = page
          @per_page = per_page
          @total_count = total_count
          @total_pages = total_pages
          freeze
        end

        private

        def validate_integer(value, minimum:)
          return if value.is_a?(Integer) && value >= minimum

          raise ArgumentError, "pagination metadata must be bounded integers"
        end
      end
    end
  end
end
