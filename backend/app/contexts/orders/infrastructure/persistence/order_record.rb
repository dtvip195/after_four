module Orders
  module Infrastructure
    module Persistence
      class OrderRecord < ApplicationRecord
        self.table_name = "orders"

        has_many :order_item_records,
          class_name: "Orders::Infrastructure::Persistence::OrderItemRecord",
          foreign_key: :order_id,
          inverse_of: :order_record,
          dependent: :restrict_with_exception

        validates :branch_id, :created_by_actor_id, :order_number, :channel, :status,
          :currency_code, :creation_idempotency_key, :creation_request_fingerprint, presence: true
        validates :channel, inclusion: { in: Domain::ValueObjects::ServiceChannel::VALUES }
        validates :status, inclusion: { in: Domain::Aggregates::Order::STATUSES }
        validates :total_amount, numericality: { only_integer: true, greater_than_or_equal_to: 0 }
        validate :positive_total_after_draft
        validates :currency_code, format: { with: /\A[A-Z]{3}\z/ }
        validates :creation_request_fingerprint, format: { with: /\A[0-9a-f]{64}\z/ }
        validates :confirmation_request_fingerprint,
          format: { with: /\A[0-9a-f]{64}\z/ },
          allow_nil: true
        validates :commercial_schema_version, inclusion: { in: [ 1, 2 ] }
        validates :table_reference, length: { maximum: 32 }, allow_nil: true
        validate :table_reference_requires_dine_in
        before_validation :default_stage_e_totals

        private

        def positive_total_after_draft
          return if status == "draft" || total_amount.to_i.positive?

          errors.add(:total_amount, "must be positive after Draft")
        end

        def default_stage_e_totals
          self.gross_total_amount = total_amount if gross_total_amount.nil? && !total_amount.nil?
          self.loyalty_redemption_amount = 0 if loyalty_redemption_amount.nil?
        end

        def table_reference_requires_dine_in
          return if table_reference.nil? || channel == "dine_in"

          errors.add(:table_reference, "is available only for dine-in Orders")
        end
      end
    end
  end
end
