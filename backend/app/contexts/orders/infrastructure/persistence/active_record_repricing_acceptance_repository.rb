module Orders
  module Infrastructure
    module Persistence
      class ActiveRecordRepricingAcceptanceRepository
        include Application::Ports::RepricingAcceptanceRepository

        def next_sequence_for(order_item_id:)
          OrderRepricingAcceptanceRecord.where(order_item_id: order_item_id).maximum(:acceptance_sequence).to_i + 1
        end

        def append_all(acceptances)
          acceptances.each do |acceptance|
            OrderRepricingAcceptanceRecord.create!(acceptance.to_h)
          end
        end
      end
    end
  end
end
