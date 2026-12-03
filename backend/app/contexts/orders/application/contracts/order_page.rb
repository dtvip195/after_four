module Orders
  module Application
    module Contracts
      OrderPage = Data.define(:orders, :limit, :next_cursor) do
        def initialize(orders:, **)
          super(orders: orders.dup.freeze, **)
        end
      end
    end
  end
end
