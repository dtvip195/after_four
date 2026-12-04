module Catalog
  module Application
    module Ports
      module BranchCommercialMenuReader
        Item = Data.define(:variant_id, :position, :assortment_id)
        Snapshot = Data.define(
          :organization_id,
          :branch_id,
          :publication_revision,
          :publication_status,
          :menu_lock_version,
          :assortment_digest
        )

        class Result
          STATUSES = %i[found not_found inconsistent unavailable snapshot_changed].freeze

          attr_reader :status, :items, :snapshot, :failure_reference

          class << self
            def found(items:, snapshot:) = new(status: :found, items: items.dup.freeze, snapshot:)
            def not_found = new(status: :not_found)
            def inconsistent = new(status: :inconsistent)
            def unavailable(reference) = new(status: :unavailable, failure_reference: reference)
            def snapshot_changed = new(status: :snapshot_changed)
          end

          STATUSES.each { |candidate| define_method("#{candidate}?") { status == candidate } }

          private

          def initialize(status:, items: nil, snapshot: nil, failure_reference: nil)
            @status = status
            @items = items
            @snapshot = snapshot
            @failure_reference = failure_reference
            freeze
          end
        end

        def read(**) = raise NotImplementedError
      end
    end
  end
end
