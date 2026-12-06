class ReconcileOwnerGovernanceJob < ApplicationJob
  queue_as :default

  class ReconciliationFailure < StandardError
    attr_reader :failures

    def initialize(failures)
      @failures = failures.freeze
      super("Owner invitation/governance reconciliation failed in #{failures.length} workload(s)")
    end
  end

  def perform
    failures = []
    reconcile_workload(:invitations, failures) { invitation_reconciliation.reconcile_due! }
    reconcile_workload(:governance, failures) { governance_lifecycle.reconcile_due! }
    raise ReconciliationFailure, failures if failures.any?
  end

  private

  def reconcile_workload(name, failures)
    yield
  rescue StandardError => error
    failures << [ name, error ].freeze
  end

  def invitation_reconciliation
    OwnerInvitationReconciliation.new
  end

  def governance_lifecycle
    OwnerGovernanceLifecycle.new
  end
end
