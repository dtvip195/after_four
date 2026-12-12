module Payments
  module Application
    module Contracts
      BankTransferBeneficiary = Data.define(
        :bank_name, :account_holder, :account_number
      )
    end
  end
end
