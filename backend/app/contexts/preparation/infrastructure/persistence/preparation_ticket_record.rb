module Preparation
  module Infrastructure
    module Persistence
      class PreparationTicketRecord < ApplicationRecord
        self.table_name = "preparation_tickets"

        has_many :preparation_item_records,
          -> { order(:created_at, :id) },
          class_name: "Preparation::Infrastructure::Persistence::PreparationItemRecord",
          foreign_key: :preparation_ticket_id,
          inverse_of: :preparation_ticket_record,
          dependent: :restrict_with_exception

        validates :preparation_dispatch_id, :order_id, :brand_id, :branch_id,
          :order_number_snapshot, :source_snapshot_fingerprint, :accepted_at,
          :service_channel, :order_created_at,
          presence: true
        validates :status, inclusion: { in: Domain::Aggregates::PreparationTicket::STATUSES }
        validates :source_snapshot_fingerprint, format: { with: /\A[0-9a-f]{64}\z/ }
      end
    end
  end
end
