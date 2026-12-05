module Api
  module V1
    class PaymentActivityPresenter
      def self.render_collection(page)
        page.activities.map do |activity|
          attributes = {
            occurred_at: activity.occurred_at.iso8601(6),
            status: activity.status,
            method: activity.method,
            actor_id: activity.actor_id,
            related_id: activity.related_id,
            failure_code: activity.failure_code
          }
          if activity.amount
            attributes[:amount] = {
              amount: activity.amount.to_s,
              currency: activity.currency_code
            }
          end
          {
            type: activity.activity_type,
            id: activity.id,
            attributes: attributes
          }
        end
      end
    end
  end
end
