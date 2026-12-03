module Api
  module V1
    class PaymentStatusPresenter
      def self.render(payment)
        {
          type: "payment_status",
          id: payment.order_id,
          attributes: {
            order_id: payment.order_id,
            funding_status: payment.funding_status,
            attempt_activity: payment.attempt_activity,
            amounts: {
              target: money(payment.target_amount, payment.currency_code),
              successful: money(payment.successful_amount, payment.currency_code),
              refunded: money(payment.refunded_amount, payment.currency_code)
            },
            fully_settled_at: payment.fully_settled_at&.iso8601(6),
            updated_at: payment.updated_at.iso8601(6)
          }
        }
      end

      def self.money(amount, currency)
        { amount: amount.to_s, currency: currency }
      end
      private_class_method :money
    end
  end
end
