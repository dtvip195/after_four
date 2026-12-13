module Api
  module V1
    class PreparationHandoffPresenter
      UNCLAIMED_AFTER = 10.minutes

      def self.render(snapshot, now: Time.current)
        resource = {
          type: "preparation_handoff",
          id: snapshot.id || "ticket:#{snapshot.ticket_id}",
          attributes: {
            branch_id: snapshot.branch_id,
            ticket_id: snapshot.ticket_id,
            order_id: snapshot.order_id,
            order_number: snapshot.order_number,
            service_channel: snapshot.service_channel,
            table_reference: snapshot.table_reference,
            status: snapshot.status,
            unclaimed: snapshot.status == "ready" && snapshot.ready_at <= now - UNCLAIMED_AFTER,
            ready_at: snapshot.ready_at&.iso8601(6),
            handed_over_at: snapshot.handed_over_at&.iso8601(6),
            linkage_basis: snapshot.linkage_basis,
            confirmation_method: snapshot.confirmation_method,
            issue_count: snapshot.issue_count,
            latest_issue_reason: snapshot.latest_issue_reason,
            item_count: snapshot.item_count,
            completed_item_count: snapshot.completed_item_count,
            items: snapshot.items.map do |item|
              {
                product_name: item.product_name,
                variant_name: item.variant_name,
                modifiers: item.modifiers,
                quantity: item.quantity,
                note: item.note,
                status: item.status
              }
            end
          }
        }
        resource[:version] = snapshot.version unless snapshot.version.nil?
        resource
      end
    end
  end
end
