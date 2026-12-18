module Preparation
  module Infrastructure
    module Persistence
      class PreparationTicketMapper
        def to_domain(record)
          Domain::Aggregates::PreparationTicket.new(
            id: record.id,
            dispatch_id: record.preparation_dispatch_id,
            order_id: record.order_id,
            brand_id: record.brand_id,
            branch_id: record.branch_id,
            order_number: record.order_number_snapshot,
            service_channel: record.service_channel,
            table_reference: record.table_reference_snapshot,
            order_created_at: record.order_created_at,
            source_snapshot_fingerprint: record.source_snapshot_fingerprint,
            items: record.preparation_item_records.map { |item| item_to_domain(item) },
            status: record.status,
            started_at: record.started_at,
            completed_by_actor_id: record.completed_by_actor_id,
            completed_at: record.completed_at,
            lock_version: record.lock_version,
            accepted_at: record.accepted_at,
            created_at: record.created_at,
            updated_at: record.updated_at
          )
        end

        def build_record(ticket)
          PreparationTicketRecord.new(ticket_attributes(ticket).merge(id: ticket.id))
        end

        def apply(ticket, record)
          record.assign_attributes(ticket_attributes(ticket).except(:lock_version))
          record.updated_at_will_change!
          record
        end

        def sync_items(ticket, record)
          persisted = record.preparation_item_records.index_by { |item| item.id.to_s }
          ticket.items.each do |item|
            item_record = persisted.fetch(item.id, record.preparation_item_records.build(id: item.id))
            item_record.assign_attributes(item_attributes(ticket, item))
            item_record.save!
          end
        end

        private

        def item_to_domain(record)
          Domain::Entities::PreparationItem.new(
            id: record.id,
            source_order_item_id: record.source_order_item_id,
            product_id: record.product_id,
            product_name: record.product_name_snapshot,
            variant_id: record.variant_id,
            variant_name: record.variant_name_snapshot,
            modifier_snapshot: record.modifier_snapshot,
            source_confirmed_at: record.source_confirmed_at,
            source_price_version_id: record.source_price_version_id,
            source_publication_decision_reference: record.source_publication_decision_reference,
            source_quote_evidence_fingerprint: record.source_quote_evidence_fingerprint,
            quantity: record.quantity,
            note: record.note,
            status: record.status,
            started_by_actor_id: record.started_by_actor_id,
            started_at: record.started_at,
            completed_by_actor_id: record.completed_by_actor_id,
            completed_at: record.completed_at,
            created_at: record.created_at,
            updated_at: record.updated_at
          )
        end

        def ticket_attributes(ticket)
          {
            preparation_dispatch_id: ticket.dispatch_id,
            order_id: ticket.order_id,
            brand_id: ticket.brand_id,
            branch_id: ticket.branch_id,
            order_number_snapshot: ticket.order_number,
            service_channel: ticket.service_channel,
            table_reference_snapshot: ticket.table_reference,
            order_created_at: ticket.order_created_at,
            source_snapshot_fingerprint: ticket.source_snapshot_fingerprint,
            status: ticket.status,
            accepted_at: ticket.accepted_at,
            started_at: ticket.started_at,
            completed_by_actor_id: ticket.completed_by_actor_id,
            completed_at: ticket.completed_at,
            lock_version: ticket.lock_version,
            created_at: ticket.created_at,
            updated_at: ticket.updated_at
          }
        end

        def item_attributes(ticket, item)
          {
            order_id: ticket.order_id,
            source_order_item_id: item.source_order_item_id,
            product_id: item.product_id,
            product_name_snapshot: item.product_name,
            variant_id: item.variant_id,
            variant_name_snapshot: item.variant_name,
            modifier_snapshot: item.modifier_snapshot,
            source_confirmed_at: item.source_confirmed_at,
            source_price_version_id: item.source_price_version_id,
            source_publication_decision_reference: item.source_publication_decision_reference,
            source_quote_evidence_fingerprint: item.source_quote_evidence_fingerprint,
            quantity: item.quantity,
            note: item.note,
            status: item.status,
            started_by_actor_id: item.started_by_actor_id,
            started_at: item.started_at,
            completed_by_actor_id: item.completed_by_actor_id,
            completed_at: item.completed_at,
            created_at: item.created_at,
            updated_at: item.updated_at
          }
        end
      end
    end
  end
end
