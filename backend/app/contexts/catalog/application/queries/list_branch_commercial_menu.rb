module Catalog
  module Application
    module Queries
      class ListBranchCommercialMenu
        Result = Contracts::ListBranchCommercialMenuResult
        Reader = Ports::BranchCommercialMenuReader

        def initialize(reader:, quote_query:)
          @reader = reader
          @quote_query = quote_query
        end

        def call(scope:, page_request:, at:)
          return Result.invalid unless valid_input?(scope, page_request, at)

          read_result = reader.read(
            scope:,
            cursor: page_request.cursor,
            limit: page_request.limit + 1
          )
          return Result.inconsistent unless read_result.instance_of?(Reader::Result)
          return Result.not_found if read_result.not_found?
          return Result.inconsistent if read_result.inconsistent?
          return Result.unavailable(read_result.failure_reference) if read_result.unavailable?
          return Result.inconsistent unless valid_items?(read_result.items, page_request.limit + 1)

          rows = read_result.items.first(page_request.limit)
          quotes = rows.map do |item|
            quote_result = quote_query.call(
              scope:,
              variant_reference: Contracts::VariantReference.new(item.variant_id),
              selections: {},
              at:
            )
            return map_quote_failure(quote_result) unless quote_result&.found?

            quote_result.quote
          end
          next_cursor = if read_result.items.length > page_request.limit
            last = rows.last
            Contracts::BranchCommercialMenuCursor.new(
              position: last.position,
              assortment_id: last.assortment_id
            )
          end
          Result.found(
            Contracts::BranchCommercialMenuPage.new(
              quotes:,
              limit: page_request.limit,
              next_cursor:
            )
          )
        rescue StandardError, NotImplementedError
          raise Errors::UnexpectedFailure, Errors::UnexpectedFailure::MESSAGE, [], cause: nil
        end

        private

        attr_reader :reader, :quote_query

        def valid_input?(scope, page_request, at)
          scope.instance_of?(Contracts::CatalogScope) && !scope.branch_id.nil? &&
            page_request.instance_of?(Contracts::BranchCommercialMenuPageRequest) &&
            at.instance_of?(Time)
        end

        def valid_items?(items, maximum)
          items.is_a?(Array) && items.length <= maximum && items.all? do |item|
            item.instance_of?(Reader::Item) && uuid?(item.variant_id) &&
              item.position.is_a?(Integer) && item.position >= 0 && uuid?(item.assortment_id)
          end
        end

        def map_quote_failure(result)
          return Result.not_found if result&.not_found?
          return Result.unavailable(result.failure_reference) if result&.unavailable?

          Result.inconsistent
        end

        def uuid?(value)
          value.is_a?(String) && Contracts::BrandReference::UUID_PATTERN.match?(value)
        end
      end
    end
  end
end
