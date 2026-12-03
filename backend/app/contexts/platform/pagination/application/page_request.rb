module Platform
  module Pagination
    module Application
      class PageRequest
        DEFAULT_PAGE = 1
        DEFAULT_PER_PAGE = 25
        MAX_PAGE = 10_000
        MAX_PER_PAGE = 100

        InvalidPage = Class.new(ArgumentError)
        InvalidPerPage = Class.new(ArgumentError)

        attr_reader :page, :per_page

        def initialize(page: DEFAULT_PAGE, per_page: DEFAULT_PER_PAGE)
          @page = normalize_integer(page, error: InvalidPage)
          @per_page = normalize_integer(per_page, error: InvalidPerPage)

          raise InvalidPage unless @page.between?(DEFAULT_PAGE, MAX_PAGE)
          raise InvalidPerPage unless @per_page.between?(1, MAX_PER_PAGE)

          freeze
        end

        def offset
          (page - 1) * per_page
        end

        private

        def normalize_integer(value, error:)
          return value if value.is_a?(Integer)
          raise error unless value.is_a?(String) && value.match?(/\A[0-9]+\z/)

          Integer(value, 10)
        rescue ArgumentError, TypeError
          raise error
        end
      end
    end
  end
end
