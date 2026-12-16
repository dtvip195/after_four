require "rails_helper"

RSpec.describe "Platform Administration identity policies" do
  describe Identity::Domain::Policies::EqualOwnerGovernancePolicy do
    subject(:policy) { described_class.new }

    it "plans the exact qualified-majority-v2 thresholds and time controls" do
      active = %w[assignment-a assignment-b assignment-c assignment-d]

      expect(policy.plan(action: "add", active_assignment_ids: active)).to have_attributes(
        approval_threshold: 3,
        eligible_assignment_ids: active,
        notice_period: 48.hours,
        proposal_lifetime: 7.days,
        root_countersign_required: false,
        root_veto_permitted: false
      )
      expect(policy.plan(
        action: "remove",
        active_assignment_ids: active,
        target_assignment_id: "assignment-d"
      )).to have_attributes(
        eligible_assignment_ids: %w[assignment-a assignment-b assignment-c],
        approval_threshold: 2,
        notice_period: 72.hours,
        root_countersign_required: true
      )
      expect(policy.plan(
        action: "suspend",
        active_assignment_ids: active,
        target_assignment_id: "assignment-d"
      )).to have_attributes(approval_threshold: 2, notice_period: 24.hours)
      expect(policy.plan(
        action: "depart",
        active_assignment_ids: active,
        target_assignment_id: "assignment-d"
      )).to have_attributes(
        eligible_assignment_ids: [],
        approval_threshold: 0,
        notice_period: 72.hours,
        root_countersign_required: false,
        root_veto_permitted: true
      )
      expect(policy.plan(
        action: "emergency_suspend",
        active_assignment_ids: active,
        target_assignment_id: "assignment-d"
      )).to have_attributes(
        approval_threshold: 2,
        review_period: 72.hours,
        root_countersign_required: true
      )
    end

    it "counts only unique eligible active assignments and never lets Root supply a vote" do
      input = {
        policy_version: described_class::VERSION,
        action: "remove",
        eligible_assignment_ids: %w[assignment-a assignment-b assignment-c],
        rejecting_assignment_ids: [],
        root_required: true,
        approval_threshold: 2
      }

      expect(policy.decision(
        **input,
        approving_assignment_ids: %w[assignment-a assignment-a outsider],
        root_decision: "approve"
      )).to eq(:pending)
      expect(policy.decision(
        **input,
        approving_assignment_ids: %w[assignment-a assignment-b outsider],
        root_decision: nil
      )).to eq(:awaiting_root)
      expect(policy.decision(
        **input,
        approving_assignment_ids: %w[assignment-a assignment-b],
        root_decision: "approve"
      )).to eq(:approved)
    end

    it "allows Root to veto a signed departure during cooling without requiring Root approval" do
      input = {
        policy_version: described_class::VERSION,
        action: "depart",
        eligible_assignment_ids: [],
        approving_assignment_ids: [],
        rejecting_assignment_ids: [],
        root_required: false,
        approval_threshold: 0
      }

      expect(policy.decision(**input, root_decision: nil)).to eq(:approved)
      expect(policy.decision(**input, root_decision: "reject")).to eq(:rejected)
    end

    it "allows Root to impose emergency containment pending mandatory Owner review" do
      expect(policy.decision(
        policy_version: described_class::VERSION,
        action: "emergency_suspend",
        eligible_assignment_ids: %w[assignment-a assignment-b],
        approving_assignment_ids: [],
        rejecting_assignment_ids: [],
        root_decision: "approve",
        root_required: true,
        approval_threshold: 2
      )).to eq(:emergency_containment)
    end
  end

  describe Identity::Domain::Policies::PlatformRootFactorPolicy do
    subject(:policy) { described_class.new }

    it "requires two active factors including a non-backed-up roaming key" do
      platform = { revoked: false, authenticator_attachment: "platform", backup_eligible: true }
      roaming = { revoked: false, authenticator_attachment: "cross-platform", backup_eligible: false }

      expect(policy.activation_allowed?([ platform ])).to be(false)
      expect(policy.activation_allowed?([ platform, roaming ])).to be(true)
      expect(policy.activation_allowed?([ platform, roaming.merge(revoked: true) ])).to be(false)
      expect(policy.activation_allowed?([ platform, roaming.merge(backup_eligible: true) ])).to be(false)
    end
  end

  describe Identity::Domain::Policies::DevelopmentPlatformRootFactorPolicy do
    subject(:policy) { described_class.new }

    it "accepts one active verified platform credential in development" do
      platform = { revoked: false, authenticator_attachment: "platform", backup_eligible: true }

      expect(policy.version).to eq("root-webauthn-dev-single-factor-v1")
      expect(policy.activation_allowed?([ platform ])).to be(true)
      expect(policy.activation_allowed?([ platform.merge(revoked: true) ])).to be(false)
      expect(policy.activation_allowed?([])).to be(false)
    end
  end
end
