module Payments
  module Application
    module Contracts
      PaymentActivityPage = Data.define(:activities, :limit, :next_cursor)
    end
  end
end
