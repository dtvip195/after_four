module Orders
  module Infrastructure
    module Persistence
      class ActiveRecordTableReferenceChangeRepository
        include Application::Ports::TableReferenceChangeRepository

        def find(branch_id:, idempotency_key:)
          record = OrderTableReferenceChangeRecord.find_by(
            branch_id: branch_id, idempotency_key: idempotency_key
          )
          record && map(record)
        end

        def add(change)
          OrderTableReferenceChangeRecord.create!(
            **change.to_h.except(:id), id: change.id, created_at: change.occurred_at
          )
        rescue ActiveRecord::RecordNotUnique
          raise Application::Ports::TableReferenceChangeRepository::DuplicateRequest
        end

        private

        def map(record)
          Application::Ports::TableReferenceChangeRepository::Change.new(
            id: record.id.to_s,
            organization_id: record.organization_id.to_s,
            branch_id: record.branch_id.to_s,
            order_id: record.order_id.to_s,
            previous_reference: record.previous_reference,
            new_reference: record.new_reference,
            reason: record.reason,
            actor_id: record.actor_id.to_s,
            idempotency_key: record.idempotency_key,
            occurred_at: record.occurred_at
          )
        end
      end
    end
  end
end
