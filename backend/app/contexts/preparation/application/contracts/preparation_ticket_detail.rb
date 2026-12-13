module Preparation
  module Application
    module Contracts
      PreparationTicketDetail = Data.define(
        :id, :branch_id, :order_id, :order_number, :service_channel, :table_reference, :status, :accepted_at,
        :started_at, :completed_at, :lock_version, :created_at, :updated_at, :items
      ) do
        def initialize(items:, service_channel: "takeaway", table_reference: nil, **attributes)
          super(
            items: items.dup.freeze, service_channel: service_channel,
            table_reference: table_reference, **attributes
          )
        end
      end
    end
  end
end
