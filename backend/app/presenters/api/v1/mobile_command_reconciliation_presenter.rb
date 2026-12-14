module Api
  module V1
    class MobileCommandReconciliationPresenter
      def self.render(result)
        attributes = { outcome: result.outcome }
        attributes[:resource] = result.resource if result.resource
        attributes[:committed_at] = result.committed_at&.iso8601(6) if result.committed_at
        {
          type: "mobile_command_reconciliation",
          id: result.intent_id,
          attributes:
        }
      end
    end
  end
end
