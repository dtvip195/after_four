module Orders
  module Application
    module Contracts
      class PreparationOrderSnapshot
        attr_reader :order_id, :organization_id, :branch_id, :order_number, :channel,
          :table_reference, :status, :commercial_schema_version,
          :confirmed_at, :lock_version, :items, :source_snapshot_fingerprint

        def initialize(
          order_id:, organization_id:, branch_id:, order_number:, channel:, table_reference:,
          status:, commercial_schema_version:,
          confirmed_at:, lock_version:, items:, source_snapshot_fingerprint:
        )
          @order_id = order_id.freeze
          @organization_id = organization_id.freeze
          @branch_id = branch_id.freeze
          @order_number = order_number.freeze
          @channel = channel.freeze
          @table_reference = table_reference&.freeze
          @status = status.freeze
          @commercial_schema_version = commercial_schema_version
          @confirmed_at = confirmed_at
          @lock_version = lock_version
          @items = items.dup.freeze
          @source_snapshot_fingerprint = source_snapshot_fingerprint.freeze
          freeze
        end
      end
    end
  end
end
