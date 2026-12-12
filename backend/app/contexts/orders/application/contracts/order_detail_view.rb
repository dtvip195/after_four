module Orders
  module Application
    module Contracts
      OrderDetailView = Data.define(
        :id, :branch_id, :order_number, :channel, :status, :total_amount, :currency_code,
        :lock_version, :confirmed_at, :payment_expires_at, :items, :created_at, :updated_at
      )
    end
  end
end
