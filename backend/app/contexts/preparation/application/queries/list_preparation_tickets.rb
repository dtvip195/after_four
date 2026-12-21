module Preparation
  module Application
    module Queries
      class ListPreparationTickets
        Contracts = Application::Contracts
        Port = Application::Ports::PreparationTicketReadModel
        Result = Contracts::ListPreparationTicketsResult

        def initialize(reader:)
          @reader = reader
        end

        def call(branch_reference:, page_request:, visibility_scope:)
          return Result.invalid unless branch_reference.instance_of?(Contracts::BranchReference)
          return Result.invalid unless page_request.instance_of?(Contracts::PreparationTicketPageRequest)
          return Result.invalid unless visibility_scope.instance_of?(Contracts::OrderVisibilityScope)
          return Result.invalid unless visibility_scope.branch_id == branch_reference.value

          read_result = reader.list(
            branch_reference: branch_reference,
            status: page_request.status,
            cursor: page_request.cursor,
            limit: page_request.limit + 1,
            visibility_scope:,
            **(page_request.updated_since ? { updated_since: page_request.updated_since } : {})
          )
          map_result(read_result, branch_reference, page_request)
        rescue StandardError, NotImplementedError
          raise Errors::UnexpectedFailure, Errors::UnexpectedFailure::MESSAGE, [], cause: nil
        end

        private

        attr_reader :reader

        def map_result(read_result, branch_reference, request)
          return Result.inconsistent unless read_result.is_a?(Port::ListResult)
          return Result.inconsistent if read_result.inconsistent?
          return unavailable(read_result.failure_reference) if read_result.unavailable?
          return Result.inconsistent unless read_result.found?
          return Result.inconsistent unless valid_collection?(read_result.facts, request)

          facts = read_result.facts
          return Result.inconsistent unless facts.all? do |fact|
            valid_fact?(fact, branch_reference, request)
          end
          return Result.inconsistent unless stably_ordered?(facts)

          visible_facts = facts.first(request.limit)
          tickets = visible_facts.map { |fact| Contracts::PreparationTicketSummary.new(**fact.to_h) }
          next_cursor = if facts.length > request.limit
            last = visible_facts.last
            Contracts::PreparationTicketCursor.new(created_at: last.created_at, id: last.id)
          end
          Result.found(
            Contracts::PreparationTicketPage.new(
              tickets: tickets,
              limit: request.limit,
              next_cursor: next_cursor
            )
          )
        end

        def unavailable(reference)
          return Result.inconsistent unless reference.instance_of?(Contracts::SafeFailureReference)

          Result.unavailable(reference)
        end

        def valid_collection?(facts, request)
          facts.is_a?(Array) && facts.length <= request.limit + 1 &&
            facts.all? { |fact| fact.is_a?(Port::TicketFact) } &&
            facts.map(&:id).uniq.length == facts.length
        end

        def valid_fact?(fact, branch_reference, request)
          uuid?(fact.id) && fact.branch_id == branch_reference.value && uuid?(fact.order_id) &&
            nonempty?(fact.order_number) && ticket_status?(fact.status) &&
            valid_service_location?(fact) &&
            (request.status.nil? || fact.status == request.status) && valid_counts?(fact) &&
            valid_ticket_lifecycle?(fact) && fact.lock_version.is_a?(Integer) && fact.lock_version >= 0 &&
            time?(fact.accepted_at) && time?(fact.created_at) && time?(fact.updated_at) &&
            after_updated_since?(fact, request.updated_since) &&
            after_cursor?(fact, request.cursor)
        end

        def valid_counts?(fact)
          fact.item_count.is_a?(Integer) && fact.item_count.positive? &&
            fact.completed_item_count.is_a?(Integer) &&
            fact.completed_item_count.between?(0, fact.item_count)
        end

        def valid_ticket_lifecycle?(fact)
          case fact.status
          when "queued"
            fact.started_at.nil? && fact.completed_at.nil? && fact.completed_item_count.zero?
          when "in_progress"
            time?(fact.started_at) && fact.completed_at.nil?
          when "completed"
            time?(fact.started_at) && time?(fact.completed_at) &&
              fact.completed_item_count == fact.item_count
          else
            false
          end
        end

        def after_cursor?(fact, cursor)
          return true unless cursor

          created_at = fact.created_at.to_time.utc
          created_at > cursor.created_at || (created_at == cursor.created_at && fact.id > cursor.id)
        end

        def after_updated_since?(fact, updated_since)
          updated_since.nil? || fact.updated_at.to_time.utc > updated_since
        end

        def stably_ordered?(facts)
          facts.each_cons(2).all? do |left, right|
            left_time = left.created_at.to_time.utc
            right_time = right.created_at.to_time.utc
            left_time < right_time || (left_time == right_time && left.id < right.id)
          end
        end

        def uuid?(value)
          value.is_a?(String) && Contracts::BranchReference::UUID_PATTERN.match?(value)
        end

        def ticket_status?(value) = Domain::Aggregates::PreparationTicket::STATUSES.include?(value)
        def nonempty?(value) = value.is_a?(String) && !value.strip.empty?
        def time?(value) = value.respond_to?(:iso8601)

        def valid_service_location?(fact)
          Domain::ValueObjects::ServiceLocation.valid?(
            channel: fact.service_channel,
            table_reference: fact.table_reference
          )
        end
      end
    end
  end
end
