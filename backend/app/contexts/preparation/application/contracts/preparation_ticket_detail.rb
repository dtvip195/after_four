module Preparation
  module Application
    module Contracts
      PreparationTicketDetail = Data.define(
        :id, :branch_id, :order_id, :order_number, :status, :accepted_at,
        :started_at, :completed_at, :lock_version, :created_at, :updated_at, :items
      ) do
        def initialize(items:, **attributes)
          super(items: items.dup.freeze, **attributes)
        end
      end
    end
  end
end
