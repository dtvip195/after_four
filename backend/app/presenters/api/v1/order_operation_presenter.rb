module Api
  module V1
    class OrderOperationPresenter
      class << self
        def render(order)
          {
            type: "order",
            id: order.id.to_s,
            version: order.lock_version,
            attributes: {
              branch_id: order.branch_id,
              order_number: order.order_number,
              channel: order.channel.to_s,
              table_reference: order.table_reference,
              status: order.status,
              total: money(order.total.amount, order.total.currency_code),
              gross_total: money(order.gross_total_amount, order.total.currency_code),
              loyalty_redemption: money(order.loyalty_redemption_amount, order.total.currency_code),
              customer_id: order.customer_profile_id,
              items: order.items.map { |item| render_item(item) },
              confirmed_at: timestamp(order.confirmed_at),
              payment_expires_at: timestamp(order.payment_expires_at),
              created_at: timestamp(order.created_at),
              updated_at: timestamp(order.updated_at)
            }
          }
        end

        private

        def render_item(item)
          {
            id: item.id,
            category: { id: item.terms.category_id, name: item.terms.category_name },
            product: { id: item.terms.product_id, name: item.terms.product_name },
            variant: { id: item.terms.variant_id, name: item.terms.variant_name },
            modifiers: item.terms.modifier_snapshot,
            quantity: item.quantity,
            unit_price: money(item.terms.unit_price_amount, item.terms.currency_code),
            line_total: money(item.line_total_amount, item.terms.currency_code),
            note: item.note,
            commercial_evidence: {
              price_version_id: item.terms.price_version_id,
              publication_decision_reference: item.terms.publication_decision_reference,
              menu_revision: item.terms.menu_revision,
              quote_evaluated_at: timestamp(item.terms.evaluated_at),
              accepted_at: timestamp(item.terms.accepted_at),
              fingerprint: item.terms.evidence_fingerprint
            },
            confirmed_at: timestamp(item.confirmed_at)
          }
        end

        def money(amount, currency_code)
          { amount: amount.to_s, currency: currency_code }
        end

        def timestamp(value)
          value&.iso8601(6)
        end
      end
    end
  end
end
