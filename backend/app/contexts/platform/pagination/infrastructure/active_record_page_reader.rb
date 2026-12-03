module Platform
  module Pagination
    module Infrastructure
      class ActiveRecordPageReader
        UnorderedRelation = Class.new(ArgumentError)

        def call(relation:, request:)
          unless request.is_a?(Application::PageRequest)
            raise ArgumentError, "request must be a Platform pagination PageRequest"
          end
          raise ArgumentError, "relation must be an ActiveRecord::Relation" unless relation.is_a?(ActiveRecord::Relation)
          raise UnorderedRelation, "pagination requires an explicit deterministic order" if relation.order_values.empty?

          paginated = relation.page(request.page).per(request.per_page)
          Application::Page.new(
            items: paginated.to_a,
            page: request.page,
            per_page: request.per_page,
            total_count: paginated.total_count,
            total_pages: paginated.total_pages
          )
        end
      end
    end
  end
end
