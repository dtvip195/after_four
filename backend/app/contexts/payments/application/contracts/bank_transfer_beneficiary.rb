module Payments
  module Application
    module Contracts
      BankTransferBeneficiary = Data.define(
        :bank_name, :account_holder, :account_number, :qr_payload
      )
    end
  end
end
