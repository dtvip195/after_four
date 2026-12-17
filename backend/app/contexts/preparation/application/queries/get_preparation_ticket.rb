module Preparation
  module Application
    module Queries
      class GetPreparationTicket
        Contracts = Application::Contracts
        Port = Application::Ports::PreparationTicketReadModel
        Result = Contracts::GetPreparationTicketResult

        def initialize(reader:)
          @reader = reader
        end

        def call(branch_reference:, ticket_reference:, visibility_scope:)
          return Result.invalid unless branch_reference.instance_of?(Contracts::BranchReference)
          return Result.invalid unless ticket_reference.instance_of?(Contracts::PreparationTicketReference)
          return Result.invalid unless visibility_scope.instance_of?(Contracts::OrderVisibilityScope)
          return Result.invalid unless visibility_scope.branch_id == branch_reference.value

          map_result(
            reader.find(
              branch_reference: branch_reference,
              ticket_reference: ticket_reference,
              visibility_scope:
            ),
            branch_reference,
            ticket_reference
          )
        rescue StandardError, NotImplementedError
          raise Errors::UnexpectedFailure, Errors::UnexpectedFailure::MESSAGE, [], cause: nil
        end

        private

        attr_reader :reader

        def map_result(read_result, branch_reference, ticket_reference)
          return Result.inconsistent unless read_result.is_a?(Port::FindResult)
          return Result.not_found if read_result.not_found?
          return Result.inconsistent if read_result.inconsistent?
          return unavailable(read_result.failure_reference) if read_result.unavailable?
          return Result.inconsistent unless read_result.found?
          return Result.inconsistent unless valid_fact?(read_result.fact, branch_reference, ticket_reference)

          fact = read_result.fact
          items = fact.items.map { |item| Contracts::PreparationItemView.new(**item.to_h) }
          Result.found(
            Contracts::PreparationTicketDetail.new(**fact.to_h.except(:items), items: items)
          )
        end

        def unavailable(reference)
          return Result.inconsistent unless reference.instance_of?(Contracts::SafeFailureReference)

          Result.unavailable(reference)
        end

        def valid_fact?(fact, branch_reference, ticket_reference)
          fact.is_a?(Port::DetailFact) && fact.id == ticket_reference.value &&
            fact.branch_id == branch_reference.value && uuid?(fact.order_id) &&
            nonempty?(fact.order_number) && ticket_status?(fact.status) &&
            valid_service_location?(fact) &&
            fact.lock_version.is_a?(Integer) && fact.lock_version >= 0 &&
            time?(fact.accepted_at) && time?(fact.created_at) && time?(fact.updated_at) &&
            valid_items?(fact.items) && valid_ticket_lifecycle?(fact)
        end

        def valid_items?(items)
          items.is_a?(Array) && !items.empty? && items.all? { |item| valid_item?(item) } &&
            items.map(&:id).uniq.length == items.length
        end

        def valid_item?(item)
          item.is_a?(Port::ItemFact) && uuid?(item.id) && nonempty?(item.product_name) &&
            nonempty?(item.variant_name) && valid_json?(item.modifier_snapshot) &&
            item.quantity.is_a?(Integer) && item.quantity.positive? &&
            (item.note.nil? || nonempty?(item.note)) && item_status?(item.status) &&
            valid_item_lifecycle?(item) && time?(item.created_at) && time?(item.updated_at)
        end

        def valid_ticket_lifecycle?(fact)
          case fact.status
          when "queued"
            fact.started_at.nil? && fact.completed_at.nil? && fact.items.all? { |item| item.status == "queued" }
          when "in_progress"
            time?(fact.started_at) && fact.completed_at.nil? && fact.items.any? { |item| item.status != "queued" }
          when "completed"
            time?(fact.started_at) && time?(fact.completed_at) &&
              fact.items.all? { |item| item.status == "completed" }
          else
            false
          end
        end

        def valid_item_lifecycle?(item)
          case item.status
          when "queued"
            item.started_at.nil? && item.completed_at.nil?
          when "in_progress"
            time?(item.started_at) && item.completed_at.nil?
          when "completed"
            time?(item.started_at) && time?(item.completed_at)
          else
            false
          end
        end

        def valid_json?(value)
          case value
          when Array
            value.all? { |item| valid_json?(item) }
          when Hash
            value.all? { |key, item| key.is_a?(String) && valid_json?(item) }
          when String, Integer, Float, TrueClass, FalseClass, NilClass
            true
          else
            false
          end
        end

        def uuid?(value)
          value.is_a?(String) && Contracts::BranchReference::UUID_PATTERN.match?(value)
        end

        def ticket_status?(value) = Domain::Aggregates::PreparationTicket::STATUSES.include?(value)
        def item_status?(value) = Domain::Entities::PreparationItem::STATUSES.include?(value)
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
