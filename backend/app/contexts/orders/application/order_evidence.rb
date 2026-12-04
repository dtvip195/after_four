module Orders
  module Application
    module OrderEvidence
      require "digest"
      require "json"

      module_function

      def order_state(order)
        {
          "status" => order.status,
          "total_amount" => order.total.amount,
          "currency_code" => order.total.currency_code,
          "order_version" => order.lock_version,
          "item_count" => order.items.length
        }.freeze
      end

      def item_state(item)
        {
          "item_id" => item.id,
          "variant_id" => item.terms.variant_id,
          "price_version_id" => item.terms.price_version_id,
          "publication_decision_reference" => item.terms.publication_decision_reference,
          "evidence_fingerprint" => item.terms.evidence_fingerprint,
          "quantity" => item.quantity,
          "unit_price_amount" => item.terms.unit_price_amount,
          "line_total_amount" => item.line_total_amount,
          "currency_code" => item.terms.currency_code
        }.freeze
      end

      def repricing_states(acceptances)
        before = acceptances.map do |acceptance|
          {
            "item_id" => acceptance.order_item_id,
            "price_version_id" => acceptance.before_price_version_id,
            "publication_decision_reference" => acceptance.before_publication_decision_reference,
            "evidence_fingerprint" => acceptance.before_evidence_fingerprint,
            "unit_price_amount" => acceptance.before_unit_price_amount,
            "currency_code" => acceptance.currency_code,
            "quantity" => acceptance.quantity,
            "sequence" => acceptance.acceptance_sequence
          }
        end
        after = acceptances.map do |acceptance|
          {
            "item_id" => acceptance.order_item_id,
            "price_version_id" => acceptance.after_price_version_id,
            "publication_decision_reference" => acceptance.after_publication_decision_reference,
            "evidence_fingerprint" => acceptance.after_evidence_fingerprint,
            "unit_price_amount" => acceptance.after_unit_price_amount,
            "currency_code" => acceptance.currency_code,
            "quantity" => acceptance.quantity,
            "sequence" => acceptance.acceptance_sequence
          }
        end
        [ before.freeze, after.freeze ]
      end

      def canonical_json(state)
        JSON.generate(canonical_value(state))
      end

      def digest(state)
        Digest::SHA256.hexdigest(canonical_json(state))
      end

      def canonical_value(value)
        case value
        when Hash
          value.keys.sort.to_h { |key| [ key, canonical_value(value.fetch(key)) ] }
        when Array
          value.map { |item| canonical_value(item) }
        else
          value
        end
      end
      private_class_method :canonical_value
    end
  end
end
