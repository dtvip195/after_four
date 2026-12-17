module Preparation
  module Application
    module Ports
      module OrderSnapshotSource
        Item = Data.define(
          :source_order_item_id, :product_id, :product_name, :variant_id, :variant_name,
          :modifier_snapshot, :source_confirmed_at, :source_price_version_id,
          :source_publication_decision_reference, :source_quote_evidence_fingerprint,
          :quantity, :note
        )
        Snapshot = Data.define(
          :order_id, :brand_id, :branch_id, :order_number, :channel, :table_reference,
          :order_created_at, :source_snapshot_fingerprint, :items
        ) do
          def initialize(channel: "takeaway", table_reference: nil, **attributes)
            super(channel: channel, table_reference: table_reference, **attributes)
          end
        end

        class Result
          STATUSES = %i[found not_found unsupported inconsistent unavailable].freeze
          attr_reader :status, :snapshot, :failure_reference

          class << self
            def found(snapshot) = new(status: :found, snapshot: snapshot)
            def not_found = new(status: :not_found)
            def unsupported = new(status: :unsupported)
            def inconsistent = new(status: :inconsistent)
            def unavailable(reference) = new(status: :unavailable, failure_reference: reference)
          end

          STATUSES.each { |candidate| define_method("#{candidate}?") { status == candidate } }

          private

          def initialize(status:, snapshot: nil, failure_reference: nil)
            @status = status
            @snapshot = snapshot
            @failure_reference = failure_reference
            freeze
          end
        end

        def fetch(order_id:) = raise NotImplementedError
        def fetch_for_acceptance(order_id:) = raise NotImplementedError
      end
    end
  end
end
