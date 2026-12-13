module Preparation
  module Application
    module Contracts
      PreparationTicketSummary = Data.define(
        :id, :branch_id, :order_id, :order_number, :service_channel, :table_reference, :status, :item_count,
        :completed_item_count, :accepted_at, :started_at, :completed_at,
        :lock_version, :created_at, :updated_at
      ) do
        def initialize(service_channel: "takeaway", table_reference: nil, **attributes)
          super(service_channel: service_channel, table_reference: table_reference, **attributes)
        end
      end
    end
  end
end
