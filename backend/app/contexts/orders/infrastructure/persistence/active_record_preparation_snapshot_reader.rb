require "securerandom"

module Orders
  module Infrastructure
    module Persistence
      class ActiveRecordPreparationSnapshotReader
        include Application::Ports::PreparationSnapshotReader

        Port = Application::Ports::PreparationSnapshotReader
        Result = Port::Result
        OrderFact = Port::OrderFact
        ItemFact = Port::ItemFact

        def initialize(
          record_class: OrderRecord,
          failure_reference_generator: -> { SecureRandom.uuid }
        )
          @record_class = record_class
          @failure_reference_generator = failure_reference_generator
        end

        def find(order_id:)
          normalized_id = Domain::ValueObjects::OrderId.new(order_id).to_s
          record = record_class.includes(:order_item_records).find_by(id: normalized_id)
          return Result.not_found unless record

          items = record.order_item_records.sort_by { |item| [ item.created_at, item.id ] }.map do |item|
            ItemFact.new(
              source_order_item_id: item.id.to_s,
              product_id: item.product_id.to_s,
              product_name: item.product_name_snapshot,
              variant_id: item.variant_id.to_s,
              variant_name: item.variant_name_snapshot,
              modifier_snapshot: item.modifier_snapshot,
              quantity: item.quantity,
              note: item.note,
              confirmed_at: item.confirmed_at,
              price_version_id: item.price_version_id.to_s,
              publication_decision_reference: item.publication_decision_reference,
              quote_evidence_fingerprint: item.quote_evidence_fingerprint
            )
          end
          Result.found(
            OrderFact.new(
              order_id: record.id.to_s,
              branch_id: record.branch_id.to_s,
              order_number: record.order_number,
              status: record.status,
              commercial_schema_version: record.commercial_schema_version,
              confirmed_at: record.confirmed_at,
              lock_version: record.lock_version,
              items: items.freeze
            )
          )
        rescue ArgumentError
          Result.inconsistent
        rescue ActiveRecord::ConnectionTimeoutError,
          ActiveRecord::ConnectionFailed,
          ActiveRecord::AdapterTimeout,
          ActiveRecord::StatementTimeout
          Result.unavailable(
            Application::Contracts::SafeFailureReference.new(failure_reference_generator.call)
          )
        end

        private

        attr_reader :record_class, :failure_reference_generator
      end
    end
  end
end
