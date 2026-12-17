require "securerandom"

module Orders
  module Infrastructure
    module Persistence
      class ActiveRecordOrderReadModel
        include Application::Ports::OrderReadModel

        Port = Application::Ports::OrderReadModel
        Result = Port::ListResult
        FindResult = Port::FindResult
        Fact = Port::Fact
        DetailFact = Port::DetailFact
        ItemFact = Port::ItemFact
        BranchReference = Application::Contracts::BranchReference
        OrderReference = Application::Contracts::OrderReference
        OrderReadScope = Application::Contracts::OrderReadScope
        SafeFailureReference = Application::Contracts::SafeFailureReference

        def initialize(
          record_class: OrderRecord,
          failure_reference_generator: -> { SecureRandom.uuid }
        )
          @record_class = record_class
          @failure_reference_generator = failure_reference_generator
        end

        def list(branch_reference:, status:, cursor:, limit:, read_scope:)
          validate_input!(branch_reference, status, cursor, limit, read_scope)
          relation = record_class.where(branch_id: branch_reference.value)
          relation = apply_read_scope(relation, read_scope)
          relation = relation.where(status: status) if status
          if cursor
            relation = relation.where(
              "updated_at < :updated_at OR (updated_at = :updated_at AND id > :id)",
              updated_at: cursor.updated_at,
              id: cursor.id
            )
          end
          rows = relation
            .order(updated_at: :desc, id: :asc)
            .limit(limit)
            .pluck(
              :id, :branch_id, :order_number, :channel, :table_reference, :status, :total_amount,
              :gross_total_amount, :loyalty_redemption_amount, :customer_profile_id, :currency_code,
              :lock_version, :created_at, :updated_at
            )

          Result.found(facts: rows.map { |row| Fact.new(**Fact.members.zip(row).to_h) }.freeze)
        rescue ActiveRecord::ConnectionTimeoutError,
          ActiveRecord::ConnectionFailed,
          ActiveRecord::AdapterTimeout,
          ActiveRecord::StatementTimeout
          Result.unavailable(SafeFailureReference.new(failure_reference_generator.call))
        end

        def find(branch_reference:, order_reference:, read_scope:)
          unless branch_reference.instance_of?(BranchReference)
            raise ArgumentError, "branch_reference must be typed"
          end
          unless order_reference.instance_of?(OrderReference)
            raise ArgumentError, "order_reference must be typed"
          end
          validate_read_scope!(read_scope, branch_reference)

          relation = record_class
            .where(branch_id: branch_reference.value)
          relation = apply_read_scope(relation, read_scope)
          record = relation
            .includes(:order_item_records)
            .find_by(id: order_reference.value)
          record ? FindResult.found(detail_fact(record)) : FindResult.not_found
        rescue ActiveRecord::ConnectionTimeoutError,
          ActiveRecord::ConnectionFailed,
          ActiveRecord::AdapterTimeout,
          ActiveRecord::StatementTimeout
          FindResult.unavailable(SafeFailureReference.new(failure_reference_generator.call))
        end

        def list_for_customer(branch_reference:, customer_id:, limit:, read_scope:)
          unless branch_reference.instance_of?(BranchReference) &&
              customer_id.to_s.match?(BranchReference::UUID_PATTERN) &&
              limit.is_a?(Integer) && limit.between?(1, 100)
            raise ArgumentError, "customer Order query is invalid"
          end
          validate_read_scope!(read_scope, branch_reference)
          relation = record_class.where(
            branch_id: branch_reference.value,
            customer_profile_id: customer_id
          )
          relation = apply_read_scope(relation, read_scope)
          rows = relation.order(created_at: :desc, id: :desc).limit(limit).pluck(
            :id, :branch_id, :order_number, :channel, :table_reference, :status, :total_amount,
            :gross_total_amount, :loyalty_redemption_amount, :customer_profile_id, :currency_code,
            :lock_version, :created_at, :updated_at
          )
          Result.found(facts: rows.map { |row| Fact.new(**Fact.members.zip(row).to_h) }.freeze)
        rescue ActiveRecord::ConnectionTimeoutError,
          ActiveRecord::ConnectionFailed,
          ActiveRecord::AdapterTimeout,
          ActiveRecord::StatementTimeout
          Result.unavailable(SafeFailureReference.new(failure_reference_generator.call))
        end

        private

        attr_reader :record_class, :failure_reference_generator

        def detail_fact(record)
          DetailFact.new(
            id: record.id.to_s,
            branch_id: record.branch_id.to_s,
            order_number: record.order_number,
            channel: record.channel,
            table_reference: record.table_reference,
            status: record.status,
            total_amount: record.total_amount,
            gross_total_amount: record.gross_total_amount,
            loyalty_redemption_amount: record.loyalty_redemption_amount,
            customer_profile_id: record.customer_profile_id&.to_s,
            currency_code: record.currency_code,
            lock_version: record.lock_version,
            confirmed_at: record.confirmed_at,
            payment_expires_at: record.payment_expires_at,
            items: record.order_item_records.sort_by { |item| [ item.created_at, item.id ] }
              .map { |item| item_fact(item) }.freeze,
            created_at: record.created_at,
            updated_at: record.updated_at
          )
        end

        def item_fact(item)
          ItemFact.new(
            id: item.id.to_s,
            category_id: item.category_id.to_s,
            category_name: item.category_name_snapshot,
            product_id: item.product_id.to_s,
            product_name: item.product_name_snapshot,
            variant_id: item.variant_id.to_s,
            variant_name: item.variant_name_snapshot,
            modifier_snapshot: item.modifier_snapshot,
            price_version_id: item.price_version_id.to_s,
            publication_decision_reference: item.publication_decision_reference,
            unit_price_amount: item.unit_price_amount,
            quantity: item.quantity,
            line_total_amount: item.line_total_amount,
            currency_code: item.currency_code,
            menu_revision: item.menu_revision,
            quote_evaluated_at: item.quote_evaluated_at,
            quote_accepted_at: item.quote_accepted_at,
            quote_evidence_fingerprint: item.quote_evidence_fingerprint,
            note: item.note,
            confirmed_at: item.confirmed_at
          )
        end

        def validate_input!(branch_reference, status, cursor, limit, read_scope)
          unless branch_reference.instance_of?(BranchReference)
            raise ArgumentError, "branch_reference must be typed"
          end
          unless status.nil? || Domain::Aggregates::Order::STATUSES.include?(status)
            raise ArgumentError, "status is invalid"
          end
          unless cursor.nil? || cursor.instance_of?(Application::Contracts::OrderCursor)
            raise ArgumentError, "cursor must be typed"
          end
          unless limit.is_a?(Integer) && limit.between?(1, Application::Contracts::OrderPageRequest::MAX_LIMIT + 1)
            raise ArgumentError, "limit is invalid"
          end
          validate_read_scope!(read_scope, branch_reference)
        end

        def validate_read_scope!(read_scope, branch_reference)
          unless OrderReadScope.trusted?(read_scope) && read_scope.branch_id == branch_reference.value
            raise ArgumentError, "read_scope must be trusted and match the exact Branch"
          end
        end

        def apply_read_scope(relation, read_scope)
          return relation if read_scope.mode == :all

          relation.where(created_at: read_scope.starts_at...read_scope.ends_at)
        end
      end
    end
  end
end
