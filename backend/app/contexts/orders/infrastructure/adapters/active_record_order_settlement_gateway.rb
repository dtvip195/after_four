module Orders
  module Infrastructure
    module Adapters
      class ActiveRecordOrderSettlementGateway
        include Application::Ports::OrderSettlementGateway

        def initialize(
          order_repository: Persistence::ActiveRecordOrderRepository.new,
          audit_log: ActiveRecordBranchAuditLog.new
        )
          @order_repository = order_repository
          @audit_log = audit_log
        end

        def lock(order_id)
          order_repository.lock(order_id)
        end

        def save(order)
          order_repository.save(order)
        end

        def record_late_settlement_expiration(order:, now:)
          order_repository.save(order)
          audit_log.order_expired(order:, now:)
        end

        private

        attr_reader :order_repository, :audit_log
      end
    end
  end
end
