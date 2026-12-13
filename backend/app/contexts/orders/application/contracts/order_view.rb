module Orders
  module Application
    module Contracts
      OrderView = Data.define(
        :id, :branch_id, :order_number, :channel, :table_reference, :status, :total_amount, :currency_code,
        :lock_version, :created_at, :updated_at
      ) do
        def initialize(table_reference: nil, **attributes)
          super(table_reference: table_reference, **attributes)
        end
      end
    end
  end
end
