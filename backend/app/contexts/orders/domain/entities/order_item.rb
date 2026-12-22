module Orders
  module Domain
    module Entities
      class OrderItem
        MAX_QUANTITY = 99
        MAX_AMOUNT = 9_223_372_036_854_775_807

        attr_reader :id, :terms, :quantity, :line_total_amount, :note, :confirmed_at,
          :created_at, :updated_at

        def initialize(
          id:,
          terms:,
          quantity:,
          note:,
          created_at:,
          updated_at:,
          confirmed_at: nil
        )
          @id = canonical_uuid(id)
          @terms = accepted_terms(terms)
          @quantity = normalize_quantity(quantity)
          @line_total_amount = calculate_line_total(@terms.unit_price_amount, @quantity)
          @note = normalize_note(note)
          @confirmed_at = confirmed_at
          @created_at = required_time(created_at)
          @updated_at = required_time(updated_at)
        end

        def change_quantity(quantity:, now:)
          ensure_draft!
          normalized = normalize_quantity(quantity)
          @line_total_amount = calculate_line_total(terms.unit_price_amount, normalized)
          @quantity = normalized
          @updated_at = required_time(now)
        end

        # A commercial line is mergeable only when all customer-visible choices
        # are identical. The product and variant identities cover the base item
        # and size; the accepted modifier snapshot covers toppings/options; the
        # note remains part of the line identity because it changes preparation.
        def same_commercial_line?(terms:, note:)
          self.terms.product_id == terms.product_id &&
            self.terms.variant_id == terms.variant_id &&
            self.terms.modifier_snapshot == terms.modifier_snapshot &&
            self.note == normalize_note(note)
        end

        def reprice(terms:, now:)
          ensure_draft!
          replacement = accepted_terms(terms)
          @line_total_amount = calculate_line_total(replacement.unit_price_amount, quantity)
          @terms = replacement
          @updated_at = required_time(now)
        end

        def confirm!(now:)
          @confirmed_at ||= required_time(now)
        end

        def confirmed?
          !confirmed_at.nil?
        end

        private

        def canonical_uuid(value)
          canonical = value.to_s.downcase
          unless canonical.match?(Aggregates::Order::UUID_FORMAT)
            raise ArgumentError, "Order Item identity must be a UUID"
          end

          canonical.freeze
        end

        def accepted_terms(value)
          return value if value.is_a?(ValueObjects::AcceptedCommercialTerms)

          raise ArgumentError, "Order Item commercial terms must be accepted server evidence"
        end

        def normalize_quantity(value)
          normalized = Integer(value)
          unless normalized.between?(1, MAX_QUANTITY)
            raise Errors::RuleViolation.new(
              "invalid_quantity",
              "Order Item quantity must be between 1 and #{MAX_QUANTITY}"
            )
          end

          normalized
        end

        def calculate_line_total(unit_amount, item_quantity)
          total = unit_amount * item_quantity
          if total > MAX_AMOUNT
            raise Errors::RuleViolation.new("amount_out_of_range", "Order Item total exceeds bigint")
          end

          total
        end

        def normalize_note(value)
          return if value.nil?

          normalized = value.to_s.strip
          return if normalized.empty?
          raise Errors::RuleViolation.new("invalid_note", "Order Item note is too long") if normalized.length > 500

          normalized.freeze
        end

        def required_time(value)
          unless value.respond_to?(:to_time)
            raise ArgumentError, "Order Item timestamp is required"
          end

          value.to_time.utc
        end

        def ensure_draft!
          return unless confirmed?

          raise Errors::RuleViolation.new("order_not_editable", "Confirmed sold evidence is immutable")
        end
      end
    end
  end
end
