module Orders
  module Application
    module Queries
      class ListOrders
        Contracts = Application::Contracts
        Port = Application::Ports::OrderReadModel
        Result = Contracts::ListOrdersResult

        def initialize(reader:)
          @reader = reader
        end

        def call(branch_reference:, page_request:, read_scope:)
          return Result.invalid unless branch_reference.instance_of?(Contracts::BranchReference)
          return Result.invalid unless page_request.instance_of?(Contracts::OrderPageRequest)
          return Result.invalid unless valid_read_scope?(read_scope, branch_reference)

          read_result = reader.list(
            branch_reference: branch_reference,
            status: page_request.status,
            cursor: page_request.cursor,
            limit: page_request.limit + 1,
            read_scope:
          )
          map_result(read_result, branch_reference, page_request)
        rescue StandardError, NotImplementedError
          raise Errors::UnexpectedFailure, Errors::UnexpectedFailure::MESSAGE, [], cause: nil
        end

        private

        attr_reader :reader

        def valid_read_scope?(scope, branch_reference)
          Contracts::OrderReadScope.trusted?(scope) &&
            scope.branch_id == branch_reference.value
        end

        def map_result(read_result, branch_reference, request)
          return Result.inconsistent unless read_result.is_a?(Port::ListResult)
          return Result.inconsistent if read_result.inconsistent?
          return unavailable(read_result.failure_reference) if read_result.unavailable?
          return Result.inconsistent unless read_result.found?
          return Result.inconsistent unless valid_collection?(read_result.facts, request)

          facts = read_result.facts
          facts.each do |fact|
            return Result.inconsistent unless valid_fact?(fact, branch_reference, request)
          end
          return Result.inconsistent unless stably_ordered?(facts)

          visible_facts = facts.first(request.limit)
          views = visible_facts.map do |fact|
            Contracts::OrderView.new(**fact.to_h)
          end
          next_cursor = if facts.length > request.limit
            last = visible_facts.last
            Contracts::OrderCursor.new(updated_at: last.updated_at, id: last.id)
          end
          page = Contracts::OrderPage.new(
            orders: views,
            limit: request.limit,
            next_cursor: next_cursor
          )
          Result.found(page)
        end

        def unavailable(reference)
          return Result.inconsistent unless reference.instance_of?(Contracts::SafeFailureReference)

          Result.unavailable(reference)
        end

        def valid_collection?(facts, request)
          facts.is_a?(Array) && facts.length <= request.limit + 1 &&
            facts.map { |fact| fact.id if fact.is_a?(Port::Fact) }.uniq.length == facts.length
        end

        def valid_fact?(fact, branch_reference, request)
          fact.is_a?(Port::Fact) && uuid?(fact.id) && fact.branch_id == branch_reference.value &&
            nonempty?(fact.order_number) && Domain::ValueObjects::ServiceChannel::VALUES.include?(fact.channel) &&
            valid_table_reference?(fact) &&
            Domain::Aggregates::Order::STATUSES.include?(fact.status) &&
            (request.status.nil? || fact.status == request.status) &&
            valid_total?(fact) &&
            (fact.customer_profile_id.nil? || uuid?(fact.customer_profile_id)) &&
            fact.currency_code.is_a?(String) && fact.currency_code.match?(/\A[A-Z]{3}\z/) &&
            fact.lock_version.is_a?(Integer) && fact.lock_version >= 0 &&
            fact.created_at.respond_to?(:iso8601) && fact.updated_at.respond_to?(:iso8601) &&
            after_cursor?(fact, request.cursor)
        end

        def after_cursor?(fact, cursor)
          return true unless cursor

          updated_at = fact.updated_at.to_time.utc
          updated_at < cursor.updated_at || (updated_at == cursor.updated_at && fact.id > cursor.id)
        end

        def stably_ordered?(facts)
          facts.each_cons(2).all? do |left, right|
            left_time = left.updated_at.to_time.utc
            right_time = right.updated_at.to_time.utc
            left_time > right_time || (left_time == right_time && left.id < right.id)
          end
        end

        def valid_total?(fact)
          fact.total_amount.is_a?(Integer) &&
            (fact.status == "draft" ? fact.total_amount >= 0 : fact.total_amount.positive?) &&
            fact.gross_total_amount.is_a?(Integer) && fact.gross_total_amount >= fact.total_amount &&
            fact.loyalty_redemption_amount.is_a?(Integer) &&
            fact.loyalty_redemption_amount >= 0 &&
            fact.total_amount == fact.gross_total_amount - fact.loyalty_redemption_amount
        end

        def uuid?(value) = value.is_a?(String) && Contracts::BranchReference::UUID_PATTERN.match?(value)
        def nonempty?(value) = value.is_a?(String) && !value.strip.empty?

        def valid_table_reference?(fact)
          return fact.table_reference.nil? unless fact.channel == "dine_in"
          return true if fact.table_reference.nil?

          Domain::ValueObjects::TableReference.new(fact.table_reference)
          true
        rescue ArgumentError
          false
        end
      end
    end
  end
end
