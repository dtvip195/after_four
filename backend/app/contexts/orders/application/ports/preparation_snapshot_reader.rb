module Orders
  module Application
    module Ports
      module PreparationSnapshotReader
        ItemFact = Data.define(
          :source_order_item_id, :product_id, :product_name, :variant_id, :variant_name,
          :modifier_snapshot, :quantity, :note, :confirmed_at, :price_version_id,
          :publication_decision_reference, :quote_evidence_fingerprint
        )
        OrderFact = Data.define(
          :order_id, :branch_id, :order_number, :channel, :table_reference, :status, :commercial_schema_version,
          :created_at, :confirmed_at, :lock_version, :items
        ) do
          def initialize(channel: "takeaway", table_reference: nil, **attributes)
            super(channel: channel, table_reference: table_reference, **attributes)
          end
        end

        class Result
          STATUSES = %i[found not_found inconsistent unavailable].freeze
          attr_reader :status, :fact, :failure_reference

          class << self
            def found(fact) = new(status: :found, fact: fact)
            def not_found = new(status: :not_found)
            def inconsistent = new(status: :inconsistent)
            def unavailable(reference) = new(status: :unavailable, failure_reference: reference)
          end

          STATUSES.each { |candidate| define_method("#{candidate}?") { status == candidate } }

          private

          def initialize(status:, fact: nil, failure_reference: nil)
            @status = status
            @fact = fact
            @failure_reference = failure_reference
            freeze
          end
        end

        def find(order_id:, lock:) = raise NotImplementedError
      end
    end
  end
end
