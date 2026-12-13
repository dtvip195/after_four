module Orders
  module Infrastructure
    module Persistence
      class OrderMapper
        def to_domain(record)
          Domain::Aggregates::Order.new(
            id: record.id,
            branch_id: record.branch_id,
            created_by_actor_id: record.created_by_actor_id,
            order_number: record.order_number,
            channel: record.channel,
            table_reference: record.table_reference,
            status: record.status,
            total: Domain::ValueObjects::OrderTotal.new(
              amount: record.total_amount,
              currency_code: record.currency_code
            ),
            creation_idempotency_key: record.creation_idempotency_key,
            creation_request_fingerprint: record.creation_request_fingerprint,
            commercial_schema_version: record.commercial_schema_version,
            confirmation_idempotency_key: record.confirmation_idempotency_key,
            confirmation_request_fingerprint: record.confirmation_request_fingerprint,
            confirmed_at: record.confirmed_at,
            payment_expires_at: record.payment_expires_at,
            expired_at: record.expired_at,
            held_at: record.held_at,
            hold_reason: record.hold_reason,
            hold_idempotency_key: record.hold_idempotency_key,
            customer_profile_id: record.customer_profile_id,
            gross_total_amount: record.gross_total_amount,
            loyalty_redemption_amount: record.loyalty_redemption_amount,
            lock_version: record.lock_version,
            created_at: record.created_at,
            updated_at: record.updated_at,
            items: record.order_item_records.order(:created_at, :id).map { |item| item_to_domain(item) }
          )
        end

        def build_record(order)
          OrderRecord.new(
            base_attributes(order).merge(id: order.id.to_s, lock_version: order.lock_version)
          )
        end

        def apply(order, record)
          record.assign_attributes(base_attributes(order))
          record
        end

        def sync_items(order, record)
          persisted = record.order_item_records.index_by { |item| item.id.to_s }
          current_ids = order.items.map(&:id)
          persisted.each_value do |item_record|
            item_record.destroy! unless current_ids.include?(item_record.id.to_s)
          end
          order.items.each do |item|
            item_record = persisted[item.id] || record.order_item_records.build(id: item.id)
            item_record.assign_attributes(item_attributes(item))
            item_record.save!
          end
        end

        private

        def item_to_domain(record)
          terms = Domain::ValueObjects::AcceptedCommercialTerms.new(
            category_id: record.category_id,
            category_name: record.category_name_snapshot,
            product_id: record.product_id,
            product_name: record.product_name_snapshot,
            variant_id: record.variant_id,
            variant_name: record.variant_name_snapshot,
            modifier_snapshot: record.modifier_snapshot,
            price_version_id: record.price_version_id,
            publication_decision_reference: record.publication_decision_reference,
            unit_price_amount: record.unit_price_amount,
            currency_code: record.currency_code,
            menu_revision: record.menu_revision,
            evaluated_at: record.quote_evaluated_at,
            accepted_at: record.quote_accepted_at,
            evidence_fingerprint: record.quote_evidence_fingerprint
          )
          Domain::Entities::OrderItem.new(
            id: record.id,
            terms: terms,
            quantity: record.quantity,
            note: record.note,
            confirmed_at: record.confirmed_at,
            created_at: record.created_at,
            updated_at: record.updated_at
          )
        end

        def item_attributes(item)
          {
            category_id: item.terms.category_id,
            category_name_snapshot: item.terms.category_name,
            product_id: item.terms.product_id,
            product_name_snapshot: item.terms.product_name,
            variant_id: item.terms.variant_id,
            variant_name_snapshot: item.terms.variant_name,
            modifier_snapshot: item.terms.modifier_snapshot,
            price_version_id: item.terms.price_version_id,
            publication_decision_reference: item.terms.publication_decision_reference,
            unit_price_amount: item.terms.unit_price_amount,
            quantity: item.quantity,
            line_total_amount: item.line_total_amount,
            currency_code: item.terms.currency_code,
            menu_revision: item.terms.menu_revision,
            quote_evaluated_at: item.terms.evaluated_at,
            quote_accepted_at: item.terms.accepted_at,
            quote_evidence_fingerprint: item.terms.evidence_fingerprint,
            note: item.note,
            confirmed_at: item.confirmed_at,
            created_at: item.created_at,
            updated_at: item.updated_at
          }
        end

        def base_attributes(order)
          {
            branch_id: order.branch_id,
            created_by_actor_id: order.created_by_actor_id,
            order_number: order.order_number,
            channel: order.channel.to_s,
            table_reference: order.table_reference,
            status: order.status,
            total_amount: order.total.amount,
            gross_total_amount: order.gross_total_amount,
            loyalty_redemption_amount: order.loyalty_redemption_amount,
            customer_profile_id: order.customer_profile_id,
            currency_code: order.total.currency_code,
            creation_idempotency_key: order.creation_idempotency_key,
            creation_request_fingerprint: order.creation_request_fingerprint,
            commercial_schema_version: order.commercial_schema_version,
            confirmation_idempotency_key: order.confirmation_idempotency_key,
            confirmation_request_fingerprint: order.confirmation_request_fingerprint,
            confirmed_at: order.confirmed_at,
            payment_expires_at: order.payment_expires_at,
            expired_at: order.expired_at,
            held_at: order.held_at,
            hold_reason: order.hold_reason,
            hold_idempotency_key: order.hold_idempotency_key,
            created_at: order.created_at,
            updated_at: order.updated_at
          }
        end
      end
    end
  end
end
