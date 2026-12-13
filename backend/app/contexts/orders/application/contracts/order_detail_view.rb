module Orders
  module Application
    module Contracts
      OrderDetailView = Data.define(
        :id, :branch_id, :order_number, :channel, :table_reference, :status, :total_amount,
        :gross_total_amount, :loyalty_redemption_amount, :customer_profile_id, :currency_code,
        :lock_version, :confirmed_at, :payment_expires_at, :items, :created_at, :updated_at
      ) do
        def initialize(table_reference: nil, gross_total_amount: nil,
          loyalty_redemption_amount: 0, customer_profile_id: nil, **attributes)
          super(
            table_reference: table_reference,
            gross_total_amount: gross_total_amount || attributes.fetch(:total_amount),
            loyalty_redemption_amount: loyalty_redemption_amount,
            customer_profile_id: customer_profile_id,
            **attributes
          )
        end
      end
    end
  end
end
