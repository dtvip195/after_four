module Preparation
  module Application
    module Ports
      module HandoffRepository
        Item = Data.define(:product_name, :variant_name, :modifiers, :quantity, :note, :status)
        Snapshot = Data.define(
          :id, :brand_id, :branch_id, :ticket_id, :order_id, :order_number,
          :service_channel, :table_reference, :status, :ready_by_actor_id, :ready_at,
          :handed_over_by_actor_id, :handed_over_at, :linkage_basis,
          :confirmation_method, :version, :issue_count, :latest_issue_reason,
          :item_count, :completed_item_count, :items
        )
        Event = Data.define(:handoff_id, :event_type, :idempotency_key, :actor_id, :reason, :metadata)

        class NotFound < StandardError; end
        class DuplicateRequest < StandardError; end
        class Stale < StandardError
          attr_reader :current_version

          def initialize(current_version)
            @current_version = current_version
            super("Handoff version is stale")
          end
        end

        def list(**) = raise NotImplementedError
        def find(**) = raise NotImplementedError
        def find_event(**) = raise NotImplementedError
        def mark_ready(**) = raise NotImplementedError
        def hand_over(**) = raise NotImplementedError
        def report_issue(**) = raise NotImplementedError
      end
    end
  end
end
