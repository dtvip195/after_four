module Orders
  module Domain
    module ValueObjects
      class AcceptedCommercialTerms
        UUID_FORMAT = /\A[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}\z/i
        FINGERPRINT_FORMAT = /\A[0-9a-f]{64}\z/

        attr_reader :category_id, :category_name, :product_id, :product_name, :variant_id,
          :variant_name, :modifier_snapshot, :price_version_id,
          :publication_decision_reference, :unit_price_amount, :currency_code,
          :menu_revision, :evaluated_at, :accepted_at, :evidence_fingerprint

        def initialize(
          category_id:,
          category_name:,
          product_id:,
          product_name:,
          variant_id:,
          variant_name:,
          modifier_snapshot:,
          price_version_id:,
          publication_decision_reference:,
          unit_price_amount:,
          currency_code:,
          menu_revision:,
          evaluated_at:,
          accepted_at:,
          evidence_fingerprint:
        )
          @category_id = uuid(category_id, "Category")
          @category_name = text(category_name, "Category name")
          @product_id = uuid(product_id, "Product")
          @product_name = text(product_name, "Product name")
          @variant_id = uuid(variant_id, "Variant")
          @variant_name = text(variant_name, "Variant name")
          @modifier_snapshot = normalize_modifiers(modifier_snapshot)
          @price_version_id = uuid(price_version_id, "Price Version")
          @publication_decision_reference = uuid(
            publication_decision_reference,
            "Price publication decision"
          )
          @unit_price_amount = Integer(unit_price_amount)
          raise ArgumentError, "Accepted unit price must be positive" unless @unit_price_amount.positive?
          raise ArgumentError, "Accepted unit price exceeds bigint" if @unit_price_amount > Entities::OrderItem::MAX_AMOUNT

          @currency_code = currency_code.to_s.upcase.freeze
          raise ArgumentError, "Initial POS 2D commercial terms require VND" unless @currency_code == "VND"

          @menu_revision = Integer(menu_revision)
          raise ArgumentError, "Menu revision must be nonnegative" if @menu_revision.negative?

          @evaluated_at = time(evaluated_at, "Quote evaluation")
          @accepted_at = time(accepted_at, "Quote acceptance")
          unless evidence_fingerprint.to_s.match?(FINGERPRINT_FORMAT)
            raise ArgumentError, "Commercial evidence fingerprint must be a lowercase SHA-256 digest"
          end
          @evidence_fingerprint = evidence_fingerprint.to_s.freeze
          freeze
        end

        private

        def uuid(value, label)
          canonical = value.to_s.downcase
          raise ArgumentError, "#{label} identity must be a UUID" unless canonical.match?(UUID_FORMAT)

          canonical.freeze
        end

        def text(value, label)
          normalized = value.to_s.strip
          raise ArgumentError, "#{label} is required" if normalized.empty?

          normalized.freeze
        end

        def time(value, label)
          unless value.respond_to?(:to_time)
            raise ArgumentError, "#{label} timestamp is required"
          end

          value.to_time.utc
        end

        def normalize_modifiers(value)
          raise ArgumentError, "Modifier snapshot must be an Array" unless value.is_a?(Array)

          value.map do |entry|
            raise ArgumentError, "Modifier snapshot entry must be a Hash" unless entry.is_a?(Hash)

            entry.transform_keys(&:to_s).transform_values do |field|
              field.is_a?(String) ? field.dup.freeze : field
            end.freeze
          end.freeze
        end
      end
    end
  end
end
