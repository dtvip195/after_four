module Orders
  module Infrastructure
    module Persistence
      class ActiveRecordOrderRepository
        include Application::Ports::OrderRepository

        CREATION_KEY_CONSTRAINT = "index_orders_on_branch_and_creation_key"

        def initialize(mapper: OrderMapper.new)
          @mapper = mapper
          @locked_records = {}
        end

        def find_by_creation_key(branch_id:, idempotency_key:)
          record = OrderRecord.find_by(
            branch_id: branch_id,
            creation_idempotency_key: idempotency_key
          )
          record && mapper.to_domain(record)
        end

        def add(order)
          OrderRecord.transaction do
            record = mapper.build_record(order)
            record.save!
            mapper.sync_items(order, record)
          end
        rescue ActiveRecord::RecordNotUnique => error
          raise unless constraint_name(error) == CREATION_KEY_CONSTRAINT

          raise Application::Ports::OrderRepository::DuplicateCreationKey
        end

        def lock(order_id)
          record = OrderRecord.lock.find(order_id)
          locked_records[order_id.to_s] = record
          mapper.to_domain(record)
        rescue ActiveRecord::RecordNotFound
          raise Application::Ports::OrderRepository::NotFound
        end

        def save(order)
          record = locked_records.fetch(order.id.to_s) do
            raise Application::Ports::OrderRepository::OrderNotLocked,
              "Order must be locked through this repository before it can be saved"
          end
          OrderRecord.transaction do
            mapper.apply(order, record).save!
            mapper.sync_items(order, record)
          end
        end

        def expiration_candidate_ids(now:)
          OrderRecord.where(status: "confirmed", payment_expires_at: ..now)
            .order(:payment_expires_at, :id)
            .pluck(:id)
        end

        private

        attr_reader :mapper, :locked_records

        def constraint_name(error)
          error.cause&.result&.error_field(PG::Result::PG_DIAG_CONSTRAINT_NAME)
        end
      end
    end
  end
end
