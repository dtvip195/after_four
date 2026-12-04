module Orders
  module Application
    module CommercialQuoteSupport
      module_function

      def accepted_quote!(result, authorization)
        unless result.is_a?(Ports::CommercialQuoteGateway::Result) && result.found? &&
            result.quote.is_a?(Ports::CommercialQuoteGateway::Quote) && result.quote.accepted?
          code = result.respond_to?(:unavailable?) && result.unavailable? ? "service_unavailable" : "product_unavailable"
          raise Domain::Errors::RuleViolation.new(code, "Commercial Quote is not accepted")
        end
        quote = result.quote
        unless quote.branch_id == authorization.branch_id && quote.publication_decision_reference
          raise Domain::Errors::RuleViolation.new("product_unavailable", "Commercial Quote authority is invalid")
        end

        quote
      end

      def terms_for(quote, accepted_at:)
        Domain::ValueObjects::AcceptedCommercialTerms.new(
          category_id: quote.category_id,
          category_name: quote.category_name,
          product_id: quote.product_id,
          product_name: quote.product_name,
          variant_id: quote.variant_id,
          variant_name: quote.variant_name,
          modifier_snapshot: quote.modifier_snapshot,
          price_version_id: quote.price_version_id,
          publication_decision_reference: quote.publication_decision_reference,
          unit_price_amount: quote.unit_price_amount,
          currency_code: quote.currency_code,
          menu_revision: quote.menu_revision,
          evaluated_at: quote.evaluated_at,
          accepted_at: accepted_at,
          evidence_fingerprint: quote.evidence_fingerprint
        )
      rescue ArgumentError
        raise Domain::Errors::RuleViolation.new("product_unavailable", "Commercial Quote evidence is invalid")
      end

      def selections_for(item)
        item.terms.modifier_snapshot.each_with_object({}) do |entry, selections|
          group_id = entry.fetch("group_id")
          selections[group_id] ||= []
          selections[group_id] << entry.fetch("option_id")
        end.transform_values(&:sort)
      end
    end
  end
end
