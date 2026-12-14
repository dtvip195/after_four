module CashManagement
  module Infrastructure
    module Persistence
      class ActiveRecordMobileCommandLookup
        SUPPORTED_OPERATIONS = %w[cash.session.open cash.session.count].freeze

        def call(operation:, organization_id:, branch_id:, actor_id:, target:, idempotency_key:)
          case operation
          when "cash.session.open"
            record = CashSessionRecord.find_by(
              organization_id:, branch_id:, custodian_actor_id: actor_id, open_idempotency_key: idempotency_key
            )
            return unless record && target["branch_id"] == branch_id
            { type: "cash_session", id: record.id, version: record.lock_version, committed_at: record.opened_at }
          when "cash.session.count"
            count = CashCountRecord.find_by(
              organization_id:, branch_id:, actor_id:, idempotency_key:, cash_session_id: target["cash_session_id"]
            )
            return unless count
            session = CashSessionRecord.find_by(id: count.cash_session_id, organization_id:, branch_id:)
            return unless session
            { type: "cash_session", id: session.id, version: session.lock_version, committed_at: count.counted_at }
          end
        end
      end
    end
  end
end
