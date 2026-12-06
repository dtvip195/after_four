require "json"
require "securerandom"

proposal = Identity::Infrastructure::Persistence::OwnerMembershipProposalRecord.find_by!(
  policy_version: Identity::Domain::Policies::EqualOwnerGovernancePolicy::LEGACY_VERSION,
  status: "pending"
)
lifecycle = OwnerGovernanceLifecycle.new
lifecycle.resolve!(proposal.id)
proposal.reload
raise "legacy proposal did not reach awaiting_root" unless proposal.status == "awaiting_root"

IdentityAdministrationComposition.governance_repository.create_decision(attributes: {
  proposal_id: proposal.id,
  decider_type: "platform_root",
  decider_id: SecureRandom.uuid,
  decider_membership_id: nil,
  decision: "approve",
  reason: "Retained v1 Root countersign",
  authentication_session_id: SecureRandom.uuid,
  assurance_level: "root_step_up",
  decided_at: Time.current
})
lifecycle.resolve!(proposal.id)
proposal.reload
target = Identity::Infrastructure::Persistence::BrandOwnerMembershipRecord.find(
  proposal.target_membership_id
)
decisions = Identity::Infrastructure::Persistence::OwnerMembershipDecisionRecord.where(
  proposal_id: proposal.id
)

puts "LEGACY_GOVERNANCE_EVIDENCE=#{JSON.generate(
  proposal_id: proposal.id,
  policy_version: proposal.policy_version,
  status: proposal.status,
  target_membership_status: target.status,
  legacy_decision_count: decisions.where(assurance_level: "legacy_unrecorded").count,
  root_decision_count: decisions.where(decider_type: "platform_root").count
)}"
