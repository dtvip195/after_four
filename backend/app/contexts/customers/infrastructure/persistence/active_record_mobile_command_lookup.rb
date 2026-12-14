module Customers
  module Infrastructure
    module Persistence
      class ActiveRecordMobileCommandLookup
        SUPPORTED_OPERATIONS = %w[customer.register].freeze

        def call(operation:, organization_id:, branch_id:, actor_id:, target:, idempotency_key:)
          return unless operation == "customer.register" && target["branch_id"] == branch_id
          record = CustomerProfileRecord.find_by(
            organization_id:, created_branch_id: branch_id, created_by_actor_id: actor_id,
            creation_idempotency_key: idempotency_key
          )
          return unless record

          { type: "customer", id: record.id, version: record.lock_version, committed_at: record.created_at }
        end
      end
    end
  end
end
