require "securerandom"

module Preparation
  module Infrastructure
    module Persistence
      class ActiveRecordPreparationTicketReadModel
        include Application::Ports::PreparationTicketReadModel

        Port = Application::Ports::PreparationTicketReadModel
        ListResult = Port::ListResult
        FindResult = Port::FindResult
        TicketFact = Port::TicketFact
        DetailFact = Port::DetailFact
        ItemFact = Port::ItemFact
        BranchReference = Application::Contracts::BranchReference
        TicketReference = Application::Contracts::PreparationTicketReference
        SafeFailureReference = Application::Contracts::SafeFailureReference

        ITEM_COUNT_SQL = Arel.sql(<<~SQL.squish).freeze
          (SELECT COUNT(*)::integer FROM preparation_items AS counted_items
            WHERE counted_items.preparation_ticket_id = preparation_tickets.id)
        SQL
        COMPLETED_ITEM_COUNT_SQL = Arel.sql(<<~SQL.squish).freeze
          (SELECT COUNT(*)::integer FROM preparation_items AS completed_items
            WHERE completed_items.preparation_ticket_id = preparation_tickets.id
              AND completed_items.status = 'completed')
        SQL
        TICKET_COLUMNS = %i[
          id branch_id order_id order_number_snapshot service_channel table_reference_snapshot
          status accepted_at started_at completed_at
          lock_version created_at updated_at
        ].freeze
        ITEM_COLUMNS = %i[
          id product_name_snapshot variant_name_snapshot modifier_snapshot quantity note status
          started_at completed_at created_at updated_at
        ].freeze
        OPERATIONAL_VISIBILITY_SQL = <<~SQL.squish.freeze
          preparation_tickets.status = 'completed' OR NOT EXISTS (
            SELECT 1
              FROM preparation_cancellation_fences AS cancellation_fences
             WHERE cancellation_fences.order_id = preparation_tickets.order_id
          )
        SQL

        def initialize(
          record_class: PreparationTicketRecord,
          item_record_class: PreparationItemRecord,
          failure_reference_generator: -> { SecureRandom.uuid }
        )
          @record_class = record_class
          @item_record_class = item_record_class
          @failure_reference_generator = failure_reference_generator
        end

        def list(branch_reference:, status:, cursor:, limit:, visibility_scope:, updated_since: nil)
          validate_list_input!(branch_reference, status, cursor, limit, visibility_scope, updated_since)
          relation = apply_visibility_scope(visible_operational_scope, visibility_scope)
            .where(preparation_tickets: { branch_id: branch_reference.value })
          relation = relation.where(preparation_tickets: { status: status }) if status
          relation = relation.where("preparation_tickets.updated_at > ?", updated_since) if updated_since
          if cursor
            relation = relation.where(
              "preparation_tickets.created_at > :created_at OR " \
                "(preparation_tickets.created_at = :created_at AND preparation_tickets.id > :id)",
              created_at: cursor.created_at,
              id: cursor.id
            )
          end
          rows = relation
            .order("preparation_tickets.created_at ASC, preparation_tickets.id ASC")
            .limit(limit)
            .pluck(
              *TICKET_COLUMNS.map { |column| "preparation_tickets.#{column}" },
              ITEM_COUNT_SQL,
              COMPLETED_ITEM_COUNT_SQL
            )

          ListResult.found(facts: rows.map { |row| ticket_fact(row) }.freeze)
        rescue *transient_database_errors
          ListResult.unavailable(SafeFailureReference.new(failure_reference_generator.call))
        end

        def find(branch_reference:, ticket_reference:, visibility_scope:)
          validate_find_input!(branch_reference, ticket_reference, visibility_scope)
          rows = apply_visibility_scope(visible_operational_scope, visibility_scope)
            .where(preparation_tickets: {
              id: ticket_reference.value,
              branch_id: branch_reference.value
            })
            .joins(:preparation_item_records)
            .merge(item_record_class.order(created_at: :asc, id: :asc))
            .pluck(
              *TICKET_COLUMNS.map { |column| "preparation_tickets.#{column}" },
              *ITEM_COLUMNS.map { |column| "preparation_items.#{column}" }
            )
          return FindResult.not_found if rows.empty?

          ticket_values = rows.first.first(TICKET_COLUMNS.length)
          items = rows.map do |row|
            ItemFact.new(*row.drop(TICKET_COLUMNS.length))
          end
          FindResult.found(
            DetailFact.new(
              id: ticket_values[0],
              branch_id: ticket_values[1],
              order_id: ticket_values[2],
              order_number: ticket_values[3],
              service_channel: ticket_values[4],
              table_reference: ticket_values[5],
              status: ticket_values[6],
              accepted_at: ticket_values[7],
              started_at: ticket_values[8],
              completed_at: ticket_values[9],
              lock_version: ticket_values[10],
              created_at: ticket_values[11],
              updated_at: ticket_values[12],
              items: items
            )
          )
        rescue *transient_database_errors
          FindResult.unavailable(SafeFailureReference.new(failure_reference_generator.call))
        end

        private

        attr_reader :record_class, :item_record_class, :failure_reference_generator

        def visible_operational_scope
          record_class.where(OPERATIONAL_VISIBILITY_SQL)
        end

        def apply_visibility_scope(relation, scope)
          return relation if scope.mode == :all

          relation.where(
            "preparation_tickets.order_created_at >= ? AND preparation_tickets.order_created_at < ?",
            scope.starts_at,
            scope.ends_at
          )
        end

        def ticket_fact(row)
          TicketFact.new(
            id: row[0],
            branch_id: row[1],
            order_id: row[2],
            order_number: row[3],
            service_channel: row[4],
            table_reference: row[5],
            status: row[6],
            accepted_at: row[7],
            started_at: row[8],
            completed_at: row[9],
            lock_version: row[10],
            created_at: row[11],
            updated_at: row[12],
            item_count: row[13],
            completed_item_count: row[14]
          )
        end

        def validate_list_input!(branch_reference, status, cursor, limit, visibility_scope, updated_since)
          raise ArgumentError, "branch_reference must be typed" unless branch_reference.instance_of?(BranchReference)
          validate_visibility_scope!(visibility_scope, branch_reference)
          unless status.nil? || Domain::Aggregates::PreparationTicket::STATUSES.include?(status)
            raise ArgumentError, "status is invalid"
          end
          unless cursor.nil? || cursor.instance_of?(Application::Contracts::PreparationTicketCursor)
            raise ArgumentError, "cursor must be typed"
          end
          unless limit.is_a?(Integer) &&
              limit.between?(1, Application::Contracts::PreparationTicketPageRequest::MAX_LIMIT + 1)
            raise ArgumentError, "limit is invalid"
          end
          raise ArgumentError, "updated_since must be a timestamp" if updated_since && !updated_since.respond_to?(:iso8601)
        end

        def validate_find_input!(branch_reference, ticket_reference, visibility_scope)
          raise ArgumentError, "branch_reference must be typed" unless branch_reference.instance_of?(BranchReference)
          raise ArgumentError, "ticket_reference must be typed" unless ticket_reference.instance_of?(TicketReference)
          validate_visibility_scope!(visibility_scope, branch_reference)
        end

        def validate_visibility_scope!(scope, branch_reference)
          unless scope.instance_of?(Application::Contracts::OrderVisibilityScope) &&
              scope.branch_id == branch_reference.value
            raise ArgumentError, "Order visibility scope is invalid"
          end
        end

        def transient_database_errors
          [
            ActiveRecord::ConnectionTimeoutError,
            ActiveRecord::ConnectionFailed,
            ActiveRecord::AdapterTimeout,
            ActiveRecord::StatementTimeout
          ]
        end
      end
    end
  end
end
