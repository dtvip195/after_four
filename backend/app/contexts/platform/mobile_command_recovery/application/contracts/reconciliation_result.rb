module Platform
  module MobileCommandRecovery
    module Application
      module Contracts
        ReconciliationResult = Data.define(:intent_id, :outcome, :resource, :committed_at) do
          def self.unknown(intent_id)
            new(intent_id:, outcome: "unknown", resource: nil, committed_at: nil)
          end

          def self.committed(intent_id, receipt)
            new(
              intent_id:,
              outcome: "committed",
              resource: {
                type: receipt.fetch(:type),
                id: receipt.fetch(:id),
                version: receipt[:version]
              },
              committed_at: receipt.fetch(:committed_at)
            )
          end
        end
      end
    end
  end
end
