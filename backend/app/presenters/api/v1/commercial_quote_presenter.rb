module Api
  module V1
    class CommercialQuotePresenter
      def self.render(quote)
        {
          type: "commercial_quote",
          id: "#{quote.branch_id}:#{quote.variant_id}",
          attributes: {
            branch_id: quote.branch_id,
            variant_id: quote.variant_id,
            category: { id: quote.category_id, name: quote.category_name },
            product: { id: quote.product_id, name: quote.product_name },
            variant_name: quote.variant_name,
            sellable: quote.sellable?,
            accepted: quote.accepted?,
            rejection_reasons: quote.rejection_reasons.map(&:to_s),
            price: price_payload(quote.price),
            modifier_groups: quote.modifier_groups.map { |group| modifier_group_payload(group) },
            selections_valid: quote.selections_valid,
            selection_reasons: quote.selection_reasons.map(&:to_s),
            menu_revision: quote.menu_revision,
            evaluated_at: quote.evaluated_at.iso8601(6)
          }
        }
      end

      def self.price_payload(price)
        return unless price

        {
          price_version_id: price.price_version_id,
          amount_minor: price.amount.to_s,
          currency_code: price.currency_code,
          effective_from: price.effective_from.iso8601(6),
          resolved_at: price.resolved_at.iso8601(6)
        }
      end
      private_class_method :price_payload

      def self.modifier_group_payload(group)
        {
          id: group.id,
          code: group.code,
          name: group.name,
          minimum_selections: group.minimum_selections,
          maximum_selections: group.maximum_selections,
          position: group.position,
          options: group.options.map do |option|
            { id: option.id, code: option.code, name: option.name, position: option.position }
          end
        }
      end
      private_class_method :modifier_group_payload
    end
  end
end
