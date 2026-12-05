module Api
  module V1
    class PaymentOperationPresenter
      def self.render(result)
        payment = result.payment
        attempt = result.payment_attempt
        {
          type: "payment_settlement",
          id: attempt.id.to_s,
          attributes: {
            order_id: payment.order_id,
            method: attempt.method,
            funding_status: payment.funding_status,
            attempt_activity: payment.attempt_activity,
            amount: {
              amount: attempt.confirmed_amount.to_s,
              currency: attempt.currency_code
            },
            attempt_status: attempt.status,
            fully_settled_at: payment.fully_settled_at&.iso8601(6),
            preparation_status: result.preparation_dispatch&.status,
            review_status: result.review_case&.status
          }
        }
      end
    end
  end
end
