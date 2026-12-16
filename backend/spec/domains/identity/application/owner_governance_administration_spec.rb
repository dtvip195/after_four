require "rails_helper"

RSpec.describe Identity::Application::UseCases::OwnerGovernanceAdministration do
  Snapshot = Identity::Application::Contracts::OwnerGovernanceSnapshot

  let(:now) { Time.utc(2026, 12, 16, 12, 0, 0) }
  let(:actor_assignment) do
    Snapshot::Assignment.new(
      id: "11111111-1111-4111-8111-111111111111",
      brand_id: "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa",
      owner_identity_id: "22222222-2222-4222-8222-222222222222",
      status: "active",
      suspension_proposal_id: nil
    )
  end
  let(:other_assignment) do
    Snapshot::Assignment.new(
      id: "33333333-3333-4333-8333-333333333333",
      brand_id: actor_assignment.brand_id,
      owner_identity_id: "44444444-4444-4444-8444-444444444444",
      status: "active",
      suspension_proposal_id: nil
    )
  end
  let(:target_owner) do
    Snapshot::Owner.new(
      id: "55555555-5555-4555-8555-555555555555",
      email: "next-owner@example.test",
      status: "active"
    )
  end
  let(:policy) do
    Snapshot::Policy.new(
      id: "66666666-6666-4666-8666-666666666666",
      version: Identity::Domain::Policies::EqualOwnerGovernancePolicy::VERSION,
      status: "approved",
      addition_rule: "two_thirds_active_owners",
      removal_rule: "two_thirds_non_target_owners",
      root_countersign_removal: true,
      protect_final_active_owner: true,
      rules: {},
      effective_from: now
    )
  end
  let(:context) do
    instance_double(
      Identity::Application::Contracts::TrustedOwnerContext,
      owner_identity_id: actor_assignment.owner_identity_id,
      owner_brand_assignment_id: actor_assignment.id,
      brand_id: actor_assignment.brand_id,
      session_id: "77777777-7777-4777-8777-777777777777"
    )
  end
  let(:repository) { double("OwnerGovernanceRepository") }
  let(:lifecycle) { double("OwnerGovernanceLifecycle") }
  let(:audit_log) { double("PlatformSecurityAuditLog", append!: nil) }

  subject(:use_case) do
    described_class.new(
      repository:,
      lifecycle:,
      audit_log:,
      clock: -> { now },
      correlation_id: -> { "88888888-8888-4888-8888-888888888888" }
    )
  end

  it "snapshots the exact active assignment electorate and records the proposer vote for an addition" do
    allow(repository).to receive(:transaction).and_yield
    allow(repository).to receive(:assignment).and_return(actor_assignment)
    allow(repository).to receive(:active_assignments)
      .with(brand_id: actor_assignment.brand_id, lock: true)
      .and_return([ actor_assignment, other_assignment ])
    allow(repository).to receive(:owner).with(id: target_owner.id, lock: true).and_return(target_owner)
    allow(repository).to receive(:assignment_exists?).and_return(false)
    allow(repository).to receive(:current_policy).and_return(policy)
    allow(repository).to receive(:create_proposal) do |attributes:|
      expect(attributes).to include(
        action: "add",
        eligible_assignment_ids: [ actor_assignment.id, other_assignment.id ],
        approval_threshold: 2,
        notice_ends_at: now + 48.hours,
        expires_at: now + 7.days
      )
      proposal(attributes)
    end
    expect(repository).to receive(:create_decision).with(attributes: hash_including(
      decider_assignment_id: actor_assignment.id,
      decider_id: actor_assignment.owner_identity_id,
      decision: "approve"
    ))
    allow(lifecycle).to receive(:resolve!) do |record, now:|
      Identity::Application::UseCases::OwnerGovernanceLifecycle::Result.new(
        proposal: record,
        delivery_token: nil,
        event: nil
      )
    end

    result = use_case.create_proposal(
      context:,
      action: "add",
      reason: "Add an equal Owner",
      target_owner_identity_id: target_owner.id
    )

    expect(result.fetch(:proposal)).to include(
      action: "add",
      approval_threshold: 2,
      eligible_assignment_ids: [ actor_assignment.id, other_assignment.id ]
    )
  end

  it "creates a signed self-departure with no Owner electorate and a 72-hour veto window" do
    allow(repository).to receive(:transaction).and_yield
    allow(repository).to receive(:assignment).and_return(actor_assignment)
    allow(repository).to receive(:active_assignments).and_return([ actor_assignment, other_assignment ])
    allow(repository).to receive(:owner).and_return(
      Snapshot::Owner.new(
        id: actor_assignment.owner_identity_id,
        email: "owner@example.test",
        status: "active"
      )
    )
    allow(repository).to receive(:current_policy).and_return(policy)
    allow(repository).to receive(:create_proposal) do |attributes:|
      expect(attributes).to include(
        action: "depart",
        target_assignment_id: actor_assignment.id,
        eligible_assignment_ids: [],
        approval_threshold: 0,
        root_countersign_required: false,
        notice_ends_at: now + 72.hours
      )
      proposal(attributes)
    end
    expect(repository).not_to receive(:create_decision)
    allow(lifecycle).to receive(:resolve!) do |record, now:|
      Identity::Application::UseCases::OwnerGovernanceLifecycle::Result.new(
        proposal: record,
        delivery_token: nil,
        event: nil
      )
    end

    use_case.create_proposal(
      context:,
      action: "depart",
      reason: "Signed voluntary departure",
      target_assignment_id: actor_assignment.id
    )
  end

  private

  def proposal(attributes)
    Snapshot::Proposal.new(
      id: "99999999-9999-4999-8999-999999999999",
      brand_id: attributes.fetch(:brand_id),
      governance_policy_id: attributes.fetch(:governance_policy_id),
      policy_version: attributes.fetch(:policy_version),
      target_owner_identity_id: attributes.fetch(:target_owner_identity_id),
      target_assignment_id: attributes[:target_assignment_id],
      action: attributes.fetch(:action),
      status: attributes.fetch(:status),
      eligible_assignment_ids: attributes.fetch(:eligible_assignment_ids),
      approval_threshold: attributes.fetch(:approval_threshold),
      decision_rule: attributes.fetch(:decision_rule),
      root_countersign_required: attributes.fetch(:root_countersign_required),
      proposed_by_type: attributes.fetch(:proposed_by_type),
      proposed_by_id: attributes.fetch(:proposed_by_id),
      reason: attributes.fetch(:reason),
      correlation_id: attributes.fetch(:correlation_id),
      notice_ends_at: attributes[:notice_ends_at],
      execution_due_at: nil,
      review_expires_at: nil,
      expires_at: attributes.fetch(:expires_at),
      resolved_at: nil,
      executed_at: nil,
      notification_ids: [],
      revalidation_result: {}
    )
  end
end
