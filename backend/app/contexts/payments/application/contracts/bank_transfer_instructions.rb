module Payments
  module Application
    module Contracts
      BankTransferInstructions = Data.define(
        :state, :branch_id, :order_id, :order_number, :amount, :currency_code,
        :transfer_reference, :beneficiary
      )
    end
  end
end
