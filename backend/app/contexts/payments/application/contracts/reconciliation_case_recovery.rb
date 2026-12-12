module Payments
  module Application
    module Contracts
      ReconciliationCaseRecovery = Data.define(
        :id, :status, :classification, :evidence, :decisions,
        :available_actions, :intervention_required
      )
    end
  end
end
