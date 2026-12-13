module Api
  module V1
    class OrderPresenter
      class << self
        def render(order)
          detail_resource(order)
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
            table_reference: order.table_reference,
            status: order.status,
            total: {
              amount: order.total_amount.to_s,
              currency: order.currency_code
            },
            gross_total: money(order.gross_total_amount, order.currency_code),
            loyalty_redemption: money(order.loyalty_redemption_amount, order.currency_code),
            customer_id: order.customer_profile_id,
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

        def detail_resource(order)
          resource(order).merge(
            version: order.lock_version,
            attributes: attributes(order).merge(
              items: order.items.map { |item| item_resource(item) },
              confirmed_at: timestamp(order.confirmed_at),
              payment_expires_at: timestamp(order.payment_expires_at)
            )
          )
        end

        def item_resource(item)
          {
            id: item.id,
            category: { id: item.category_id, name: item.category_name },
            product: { id: item.product_id, name: item.product_name },
            variant: { id: item.variant_id, name: item.variant_name },
            modifiers: item.modifier_snapshot,
            quantity: item.quantity,
            unit_price: money(item.unit_price_amount, item.currency_code),
            line_total: money(item.line_total_amount, item.currency_code),
            note: item.note,
            commercial_evidence: {
              price_version_id: item.price_version_id,
              publication_decision_reference: item.publication_decision_reference,
              menu_revision: item.menu_revision,
              quote_evaluated_at: timestamp(item.quote_evaluated_at),
              accepted_at: timestamp(item.quote_accepted_at),
              fingerprint: item.quote_evidence_fingerprint
            },
            confirmed_at: timestamp(item.confirmed_at)
          }
        end

        def money(amount, currency)
          { amount: amount.to_s, currency: currency }
        end

        def timestamp(value)
          value&.iso8601(6)
        end
      end
    end
  end
end
