module Preparation
  module Infrastructure
    module Persistence
      class ActiveRecordHandoffRepository
        include Application::Ports::HandoffRepository
        Port = Application::Ports::HandoffRepository

        def list(brand_id:, branch_id:, visibility_scope: nil)
          tickets = scoped_tickets(brand_id:, branch_id:, visibility_scope:)
            .includes(:preparation_item_records)
            .order(completed_at: :asc, id: :asc)
          handoffs = PreparationHandoffRecord.where(preparation_ticket_id: tickets.select(:id))
            .index_by { |record| record.preparation_ticket_id.to_s }
          issues = latest_issues(handoffs.values.map(&:id))
          issue_counts = issue_counts(handoffs.values.map(&:id))
          tickets.map do |ticket|
            record = handoffs[ticket.id.to_s]
            if record
              snapshot(record, ticket, issue_counts, issues)
            elsif ticket.status == "completed"
              awaiting_ready_snapshot(ticket)
            else
              preparing_snapshot(ticket)
            end
          end
        end

        def find(brand_id:, branch_id:, handoff_id:, visibility_scope:)
          handoff = PreparationHandoffRecord.find_by(
            id: handoff_id,
            brand_id:,
            branch_id:
          )
          raise Port::NotFound unless handoff

          ticket = scoped_tickets(brand_id:, branch_id:, visibility_scope:)
            .includes(:preparation_item_records)
            .find_by(id: handoff.preparation_ticket_id)
          raise Port::NotFound unless ticket

          snapshot(
            handoff,
            ticket,
            issue_counts([ handoff.id ]),
            latest_issues([ handoff.id ])
          )
        end

        def find_event(branch_id:, event_type:, idempotency_key:)
          record = PreparationHandoffEventRecord.find_by(
            branch_id: branch_id, event_type: event_type, idempotency_key: idempotency_key
          )
          record && Port::Event.new(
            handoff_id: record.preparation_handoff_id.to_s,
            event_type: record.event_type,
            idempotency_key: record.idempotency_key,
            actor_id: record.actor_id.to_s,
            reason: record.reason,
            metadata: record.metadata
          )
        end

        def mark_ready(
          brand_id:, branch_id:, ticket_id:, actor_id:, idempotency_key:, handoff_id:, occurred_at:
        )
          result = nil
          PreparationTicketRecord.transaction do
            ticket = PreparationTicketRecord.lock.find_by(
              id: ticket_id, brand_id: brand_id, branch_id: branch_id
            )
            raise Port::NotFound unless ticket && ticket.status == "completed"

            record = PreparationHandoffRecord.create!(
              id: handoff_id,
              brand_id: brand_id,
              branch_id: branch_id,
              order_id: ticket.order_id,
              preparation_ticket_id: ticket.id,
              status: "ready",
              ready_by_actor_id: actor_id,
              ready_at: occurred_at,
              ready_idempotency_key: idempotency_key,
              lock_version: 0,
              created_at: occurred_at,
              updated_at: occurred_at
            )
            append_event(
              record: record, type: "ready_confirmed", actor_id: actor_id,
              idempotency_key: idempotency_key, metadata: {}, reason: nil, occurred_at: occurred_at
            )
            result = snapshot(record, ticket, {}, {})
          end
          result
        rescue ActiveRecord::RecordNotUnique
          raise Port::DuplicateRequest
        end

        def hand_over(
          brand_id:, branch_id:, handoff_id:, actor_id:, linkage_basis:,
          confirmation_method:, expected_version:, idempotency_key:, occurred_at:
        )
          result = nil
          PreparationHandoffRecord.transaction do
            record = PreparationHandoffRecord.lock.find_by(
              id: handoff_id, brand_id: brand_id, branch_id: branch_id
            )
            raise Port::NotFound unless record
            raise Port::Stale.new(record.lock_version) unless record.lock_version == expected_version
            ticket = PreparationTicketRecord.find(record.preparation_ticket_id)
            if linkage_basis == "table_reference" && ticket.table_reference_snapshot.blank?
              raise Domain::Errors::RuleViolation.new(
                "handoff_evidence_invalid", "This Order has no table reference"
              )
            end
            handoff = Domain::Aggregates::Handoff.new(
              id: record.id.to_s,
              ticket_id: record.preparation_ticket_id.to_s,
              order_id: record.order_id.to_s,
              branch_id: record.branch_id.to_s,
              status: record.status,
              ready_by_actor_id: record.ready_by_actor_id.to_s,
              ready_at: record.ready_at,
              handed_over_by_actor_id: record.handed_over_by_actor_id&.to_s,
              handed_over_at: record.handed_over_at,
              linkage_basis: record.linkage_basis,
              confirmation_method: record.confirmation_method,
              lock_version: record.lock_version
            )
            handoff.hand_over(
              actor_id: actor_id,
              linkage_basis: linkage_basis,
              confirmation_method: confirmation_method,
              expected_version: expected_version,
              now: occurred_at
            )
            record.update!(
              status: handoff.status,
              handed_over_by_actor_id: actor_id,
              handed_over_at: occurred_at,
              linkage_basis: linkage_basis,
              confirmation_method: confirmation_method,
              handoff_idempotency_key: idempotency_key
            )
            append_event(
              record: record, type: "handed_over", actor_id: actor_id,
              idempotency_key: idempotency_key,
              metadata: {
                "linkage_basis" => linkage_basis,
                "confirmation_method" => confirmation_method
              },
              reason: nil, occurred_at: occurred_at
            )
            result = snapshot(record, ticket, issue_counts([ record.id ]), latest_issues([ record.id ]))
          end
          result
        rescue ActiveRecord::RecordNotUnique
          raise Port::DuplicateRequest
        end

        def report_issue(
          brand_id:, branch_id:, handoff_id:, actor_id:, reason:, idempotency_key:, occurred_at:
        )
          record = PreparationHandoffRecord.find_by(
            id: handoff_id, brand_id: brand_id, branch_id: branch_id
          )
          raise Port::NotFound unless record
          normalized_reason = reason.to_s.strip.gsub(/\s+/, " ")
          raise ArgumentError, "Issue reason is required" unless normalized_reason.length.between?(1, 500)

          append_event(
            record: record, type: "issue_reported", actor_id: actor_id,
            idempotency_key: idempotency_key, metadata: {}, reason: normalized_reason,
            occurred_at: occurred_at
          )
          ticket = PreparationTicketRecord.find(record.preparation_ticket_id)
          snapshot(record.reload, ticket, issue_counts([ record.id ]), latest_issues([ record.id ]))
        rescue ActiveRecord::RecordNotUnique
          raise Port::DuplicateRequest
        end

        private

        def scoped_tickets(brand_id:, branch_id:, visibility_scope:)
          relation = PreparationTicketRecord
            .where(brand_id:, branch_id:)
            .where(ActiveRecordPreparationTicketReadModel::OPERATIONAL_VISIBILITY_SQL)
          return relation unless visibility_scope

          unless visibility_scope.instance_of?(Application::Contracts::OrderVisibilityScope) &&
              visibility_scope.branch_id == branch_id.to_s
            raise ArgumentError, "Preparation handoff visibility scope is invalid"
          end
          return relation if visibility_scope.mode == :all

          relation.where(
            "preparation_tickets.order_created_at >= ? AND preparation_tickets.order_created_at < ?",
            visibility_scope.starts_at,
            visibility_scope.ends_at
          )
        end

        def append_event(record:, type:, actor_id:, idempotency_key:, metadata:, reason:, occurred_at:)
          PreparationHandoffEventRecord.create!(
            id: SecureRandom.uuid,
            brand_id: record.brand_id,
            branch_id: record.branch_id,
            preparation_handoff_id: record.id,
            event_type: type,
            actor_id: actor_id,
            idempotency_key: idempotency_key,
            reason: reason,
            metadata: metadata,
            occurred_at: occurred_at,
            created_at: occurred_at
          )
        end

        def issue_counts(ids)
          PreparationHandoffEventRecord.where(
            preparation_handoff_id: ids, event_type: "issue_reported"
          ).group(:preparation_handoff_id).count.transform_keys(&:to_s)
        end

        def latest_issues(ids)
          PreparationHandoffEventRecord.where(
            preparation_handoff_id: ids, event_type: "issue_reported"
          ).order(:preparation_handoff_id, occurred_at: :desc, id: :desc).to_a
            .group_by { |event| event.preparation_handoff_id.to_s }.transform_values(&:first)
        end

        def awaiting_ready_snapshot(ticket)
          Port::Snapshot.new(
            id: nil,
            brand_id: ticket.brand_id.to_s,
            branch_id: ticket.branch_id.to_s,
            ticket_id: ticket.id.to_s,
            order_id: ticket.order_id.to_s,
            order_number: ticket.order_number_snapshot,
            service_channel: ticket.service_channel,
            table_reference: ticket.table_reference_snapshot,
            status: "awaiting_ready",
            ready_by_actor_id: nil,
            ready_at: nil,
            handed_over_by_actor_id: nil,
            handed_over_at: nil,
            linkage_basis: nil,
            confirmation_method: nil,
            version: nil,
            issue_count: 0,
            latest_issue_reason: nil,
            item_count: ticket.preparation_item_records.size,
            completed_item_count: completed_item_count(ticket),
            items: items(ticket)
          )
        end

        def preparing_snapshot(ticket)
          awaiting_ready_snapshot(ticket).with(status: "preparing")
        end

        def snapshot(record, ticket, counts, issues)
          Port::Snapshot.new(
            id: record.id.to_s,
            brand_id: record.brand_id.to_s,
            branch_id: record.branch_id.to_s,
            ticket_id: record.preparation_ticket_id.to_s,
            order_id: record.order_id.to_s,
            order_number: ticket.order_number_snapshot,
            service_channel: ticket.service_channel,
            table_reference: ticket.table_reference_snapshot,
            status: record.status,
            ready_by_actor_id: record.ready_by_actor_id.to_s,
            ready_at: record.ready_at,
            handed_over_by_actor_id: record.handed_over_by_actor_id&.to_s,
            handed_over_at: record.handed_over_at,
            linkage_basis: record.linkage_basis,
            confirmation_method: record.confirmation_method,
            version: record.lock_version,
            issue_count: counts.fetch(record.id.to_s, 0),
            latest_issue_reason: issues[record.id.to_s]&.reason,
            item_count: ticket.preparation_item_records.size,
            completed_item_count: completed_item_count(ticket),
            items: items(ticket)
          )
        end

        def completed_item_count(ticket)
          ticket.preparation_item_records.count { |item| item.status == "completed" }
        end

        def items(ticket)
          ticket.preparation_item_records.sort_by { |item| [ item.created_at, item.id ] }.map do |item|
            Port::Item.new(
              product_name: item.product_name_snapshot,
              variant_name: item.variant_name_snapshot,
              modifiers: item.modifier_snapshot,
              quantity: item.quantity,
              note: item.note,
              status: item.status
            )
          end.freeze
        end
      end
    end
  end
end
