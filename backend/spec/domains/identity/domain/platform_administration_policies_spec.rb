require "rails_helper"

RSpec.describe "Platform Administration identity policies" do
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

    it "accepts one active verified platform credential without backup or attachment restrictions" do
      platform = { revoked: false, authenticator_attachment: "platform", backup_eligible: true }

      expect(policy.version).to eq("root-webauthn-dev-single-factor-v1")
      expect(policy.activation_allowed?([ platform ])).to be(true)
      expect(policy.activation_allowed?([ platform.merge(revoked: true) ])).to be(false)
      expect(policy.activation_allowed?([])).to be(false)
    end
  end

  describe Identity::Domain::Policies::EqualOwnerGovernancePolicy do
    subject(:policy) { described_class.new }

    it "calculates the approved action-specific v2 thresholds and delays" do
      active = %w[owner-a owner-b owner-c owner-d]

      add = policy.plan(action: "add", active_membership_ids: active)
      removal = policy.plan(
        action: "remove",
        active_membership_ids: active,
        target_membership_id: "owner-d"
      )
      suspension = policy.plan(
        action: "suspend",
        active_membership_ids: active,
        target_membership_id: "owner-d"
      )
      departure = policy.plan(
        action: "depart",
        active_membership_ids: active,
        target_membership_id: "owner-d"
      )

      expect(add).to have_attributes(
        approval_threshold: 3,
        decision_rule: "two_thirds",
        notice_period: 48.hours,
        root_countersign_required: false
      )
      expect(removal).to have_attributes(
        eligible_membership_ids: %w[owner-a owner-b owner-c],
        approval_threshold: 2,
        notice_period: 72.hours,
        root_countersign_required: true
      )
      expect(suspension).to have_attributes(approval_threshold: 2, notice_period: 24.hours)
      expect(departure).to have_attributes(
        eligible_membership_ids: [], approval_threshold: 0,
        decision_rule: "signed_self_request", notice_period: 72.hours
      )
    end

    it "calculates exact qualified and simple-majority thresholds for electorates of one through four" do
      expected = {
        1 => { qualified: 1, simple: 1 },
        2 => { qualified: 2, simple: 2 },
        3 => { qualified: 2, simple: 2 },
        4 => { qualified: 3, simple: 3 }
      }

      expected.each do |electorate_size, thresholds|
        eligible = Array.new(electorate_size) { |index| "owner-#{index + 1}" }
        target = "target-owner"
        active_with_target = eligible + [ target ]

        expect(policy.plan(action: "add", active_membership_ids: eligible).approval_threshold)
          .to eq(thresholds.fetch(:qualified))
        expect(policy.plan(
          action: "remove",
          active_membership_ids: active_with_target,
          target_membership_id: target
        ).approval_threshold).to eq(thresholds.fetch(:qualified))
        %w[suspend emergency_suspend restore].each do |action|
          expect(policy.plan(
            action:,
            active_membership_ids: active_with_target,
            target_membership_id: target
          ).approval_threshold).to eq(thresholds.fetch(:simple))
        end
      end
    end

    it "drives reachable, threshold, Root, containment, and unreachable outcomes for n=1..4" do
      thresholds = {
        1 => { qualified: 1, simple: 1 },
        2 => { qualified: 2, simple: 2 },
        3 => { qualified: 2, simple: 2 },
        4 => { qualified: 3, simple: 3 }
      }
      action_families = {
        "add" => { family: :qualified, root_required: false },
        "remove" => { family: :qualified, root_required: true },
        "suspend" => { family: :simple, root_required: false },
        "restore" => { family: :simple, root_required: false }
      }

      thresholds.each do |electorate_size, expected|
        eligible = Array.new(electorate_size) { |index| "owner-#{index + 1}" }
        action_families.each do |action, configuration|
          threshold = expected.fetch(configuration.fetch(:family))
          below_threshold = eligible.first(threshold - 1)
          rejecting_remainder = eligible.drop(threshold - 1)
          input = {
            policy_version: described_class::VERSION,
            action:,
            eligible_membership_ids: eligible,
            root_required: configuration.fetch(:root_required),
            approval_threshold: threshold
          }

          expect(policy.decision(
            **input,
            approving_membership_ids: below_threshold,
            rejecting_membership_ids: [],
            root_decision: nil
          )).to eq(:pending), "#{action} n=#{electorate_size} must retain reachable silence"
          expect(policy.decision(
            **input,
            approving_membership_ids: below_threshold,
            rejecting_membership_ids: rejecting_remainder,
            root_decision: nil
          )).to eq(:rejected), "#{action} n=#{electorate_size} must reject only when unreachable"

          threshold_without_root = configuration.fetch(:root_required) ? :awaiting_root : :approved
          expect(policy.decision(
            **input,
            approving_membership_ids: eligible.first(threshold),
            rejecting_membership_ids: [],
            root_decision: nil
          )).to eq(threshold_without_root), "#{action} n=#{electorate_size} threshold outcome"
          next unless configuration.fetch(:root_required)

          expect(policy.decision(
            **input,
            approving_membership_ids: eligible.first(threshold),
            rejecting_membership_ids: [],
            root_decision: "approve"
          )).to eq(:approved), "#{action} n=#{electorate_size} Root countersign outcome"
        end

        emergency_threshold = expected.fetch(:simple)
        emergency_input = {
          policy_version: described_class::VERSION,
          action: "emergency_suspend",
          eligible_membership_ids: eligible,
          rejecting_membership_ids: [],
          root_required: true,
          approval_threshold: emergency_threshold
        }
        expect(policy.decision(
          **emergency_input,
          approving_membership_ids: eligible.first(emergency_threshold),
          root_decision: "approve"
        )).to eq(:approved), "emergency n=#{electorate_size} majority ratification"
        next unless emergency_threshold > 1

        expect(policy.decision(
          **emergency_input,
          approving_membership_ids: [ eligible.first ],
          root_decision: "approve"
        )).to eq(:emergency_containment), "emergency n=#{electorate_size} temporary containment"
      end
    end

    it "requires the qualified Owner threshold and any required Root countersign" do
      input = {
        policy_version: described_class::VERSION,
        action: "remove",
        eligible_membership_ids: %w[owner-a owner-b],
        rejecting_membership_ids: [],
        root_required: true,
        approval_threshold: 2
      }

      expect(policy.decision(**input, approving_membership_ids: [ "owner-a" ], root_decision: nil))
        .to eq(:pending)
      expect(policy.decision(**input, approving_membership_ids: %w[owner-b owner-a], root_decision: nil))
        .to eq(:awaiting_root)
      expect(policy.decision(**input, approving_membership_ids: %w[owner-a owner-b], root_decision: "approve"))
        .to eq(:approved)
    end

    it "treats non-response as abstention and rejects only when the threshold is unreachable" do
      expect(policy.decision(
        policy_version: described_class::VERSION,
        action: "add",
        eligible_membership_ids: %w[owner-a owner-b owner-c],
        approving_membership_ids: [ "owner-a" ],
        rejecting_membership_ids: [ "owner-b" ],
        root_decision: nil,
        root_required: false,
        approval_threshold: 2
      )).to eq(:pending)

      expect(policy.decision(
        policy_version: described_class::VERSION,
        action: "add",
        eligible_membership_ids: %w[owner-a owner-b owner-c],
        approving_membership_ids: [ "owner-a" ],
        rejecting_membership_ids: %w[owner-b owner-c],
        root_decision: nil,
        root_required: false,
        approval_threshold: 2
      )).to eq(:rejected)
    end

    it "canonicalizes duplicate and out-of-electorate decisions without inflating a threshold" do
      input = {
        policy_version: described_class::VERSION,
        action: "add",
        eligible_membership_ids: %w[owner-a owner-b owner-c],
        root_decision: nil,
        root_required: false,
        approval_threshold: 2
      }

      expect(policy.decision(
        **input,
        approving_membership_ids: %w[owner-a owner-a outsider],
        rejecting_membership_ids: []
      )).to eq(:pending)
      expect(policy.decision(
        **input,
        approving_membership_ids: %w[owner-a owner-a owner-b outsider],
        rejecting_membership_ids: []
      )).to eq(:approved)
    end

    it "makes a Root rejection terminal but never lets Root supply a missing Owner vote" do
      input = {
        policy_version: described_class::VERSION,
        action: "remove",
        eligible_membership_ids: %w[owner-a owner-b owner-c],
        rejecting_membership_ids: [],
        root_required: true,
        approval_threshold: 2
      }

      expect(policy.decision(
        **input,
        approving_membership_ids: [ "owner-a" ],
        root_decision: "approve"
      )).to eq(:pending)
      expect(policy.decision(
        **input,
        approving_membership_ids: %w[owner-a owner-b],
        root_decision: "reject"
      )).to eq(:rejected)
    end

    it "continues to resolve historical v1 proposals under unanimous v1 rules" do
      expect(policy.decision(
        policy_version: described_class::LEGACY_VERSION,
        eligible_membership_ids: %w[owner-a owner-b],
        approving_membership_ids: %w[owner-a owner-b],
        rejecting_membership_ids: [],
        root_decision: "approve",
        root_required: true
      )).to eq(:approved)

      expect(policy.decision(
        policy_version: described_class::LEGACY_VERSION,
        eligible_membership_ids: %w[owner-a owner-b],
        approving_membership_ids: [ "owner-a" ],
        rejecting_membership_ids: [ "owner-b" ],
        root_decision: nil,
        root_required: false
      )).to eq(:rejected)
    end
  end
end
