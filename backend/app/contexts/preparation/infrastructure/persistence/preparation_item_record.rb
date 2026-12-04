module Preparation
  module Infrastructure
    module Persistence
      class PreparationItemRecord < ApplicationRecord
        self.table_name = "preparation_items"

        belongs_to :preparation_ticket_record,
          class_name: "Preparation::Infrastructure::Persistence::PreparationTicketRecord",
          foreign_key: :preparation_ticket_id,
          inverse_of: :preparation_item_records

        validates :order_id, :source_order_item_id, :product_id, :product_name_snapshot,
          :variant_id, :variant_name_snapshot, :source_confirmed_at, :source_price_version_id,
          :source_publication_decision_reference, :source_quote_evidence_fingerprint, presence: true
        validates :quantity, numericality: { only_integer: true, in: 1..99 }
        validates :status, inclusion: { in: Domain::Entities::PreparationItem::STATUSES }
        validates :note, length: { in: 1..500 }, allow_nil: true
        validates :source_quote_evidence_fingerprint, format: { with: /\A[0-9a-f]{64}\z/ }
        validate :modifier_snapshot_is_an_array

        private

        def modifier_snapshot_is_an_array
          errors.add(:modifier_snapshot, "must be an Array") unless modifier_snapshot.instance_of?(Array)
        end
      end
    end
  end
end
