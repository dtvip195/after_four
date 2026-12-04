module Orders
  module Infrastructure
    module Persistence
      class OrderItemRecord < ApplicationRecord
        self.table_name = "order_items"

        belongs_to :order_record,
          class_name: "Orders::Infrastructure::Persistence::OrderRecord",
          foreign_key: :order_id,
          inverse_of: :order_item_records

        validates :category_id, :category_name_snapshot, :product_id, :product_name_snapshot,
          :variant_id, :variant_name_snapshot, :price_version_id,
          :publication_decision_reference, :currency_code, :quote_evaluated_at,
          :quote_accepted_at, :quote_evidence_fingerprint, presence: true
        validates :unit_price_amount, :line_total_amount,
          numericality: { only_integer: true, greater_than: 0 }
        validates :quantity, numericality: { only_integer: true, in: 1..99 }
        validates :menu_revision, numericality: { only_integer: true, greater_than_or_equal_to: 0 }
        validates :currency_code, inclusion: { in: [ "VND" ] }
        validates :quote_evidence_fingerprint, format: { with: /\A[0-9a-f]{64}\z/ }
        validates :note, length: { in: 1..500 }, allow_nil: true
        validate :line_total_is_exact
        validate :order_identity_is_immutable, on: :update

        private

        def line_total_is_exact
          return unless unit_price_amount && quantity && line_total_amount
          return if line_total_amount == unit_price_amount * quantity

          errors.add(:line_total_amount, "must equal unit price times quantity")
        end

        def order_identity_is_immutable
          return unless will_save_change_to_order_id?

          errors.add(:order_id, "is immutable")
        end
      end
    end
  end
end
