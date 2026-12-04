module Preparation
  module Application
    module Contracts
      PreparationTicketSummary = Data.define(
        :id, :branch_id, :order_id, :order_number, :status, :item_count,
        :completed_item_count, :accepted_at, :started_at, :completed_at,
        :lock_version, :created_at, :updated_at
      )
    end
  end
end
