module Api
  module V1
    class OrderPresenter
      class << self
        def render(order)
          resource(order)
        end

        def render_collection(page)
          page.orders.map { |order| resource(order) }
        end

        private

        def attributes(order)
          {
            branch_id: order.branch_id,
            order_number: order.order_number,
            channel: order.channel,
            status: order.status,
            total: {
              amount: order.total_amount.to_s,
              currency: order.currency_code
            },
            created_at: order.created_at.iso8601(6),
            updated_at: order.updated_at.iso8601(6)
          }
        end

        def resource(order)
          {
            type: "order",
            id: order.id,
            attributes: attributes(order)
          }
        end
      end
    end
  end
end
