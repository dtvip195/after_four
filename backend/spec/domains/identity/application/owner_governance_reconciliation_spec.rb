require "rails_helper"

RSpec.describe Identity::Application::UseCases::OwnerGovernanceLifecycle do
  it "processes later due proposals before surfacing a poison proposal" do
    repository = double("OwnerGovernanceRepository")
    allow(repository).to receive(:due_proposal_ids).and_return(%w[poison healthy])
    lifecycle = described_class.new(
      repository:,
      brand_directory: double("BrandDirectory"),
      audit_log: double("AuditLog"),
      notifications: double("Notifications")
    )
    resolved = []
    allow(lifecycle).to receive(:resolve!) do |id, now:|
      resolved << [ id, now ]
      raise "poison proposal" if id == "poison"
    end
    now = Time.utc(2026, 12, 6, 12, 0, 0)

    expect do
      lifecycle.reconcile_due!(now:)
    end.to raise_error(described_class::ReconciliationFailure) { |error|
      expect(error.failures.map(&:first)).to eq([ "poison" ])
    }
    expect(resolved).to eq([ [ "poison", now ], [ "healthy", now ] ])
  end
end

RSpec.describe ReconcileOwnerGovernanceJob do
  it "runs governance reconciliation even when invitation reconciliation fails" do
    invitation_reconciliation = double("InvitationReconciliation")
    governance_lifecycle = double("GovernanceLifecycle")
    allow(invitation_reconciliation).to receive(:reconcile_due!).and_raise("poison invitation")
    allow(governance_lifecycle).to receive(:reconcile_due!).and_return(2)
    job = described_class.new
    allow(job).to receive(:invitation_reconciliation).and_return(invitation_reconciliation)
    allow(job).to receive(:governance_lifecycle).and_return(governance_lifecycle)

    expect do
      job.perform
    end.to raise_error(described_class::ReconciliationFailure) { |error|
      expect(error.failures.map(&:first)).to eq([ :invitations ])
    }
    expect(governance_lifecycle).to have_received(:reconcile_due!)
  end
end
