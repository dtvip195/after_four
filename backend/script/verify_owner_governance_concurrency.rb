require "json"
require "securerandom"

module VerifyOwnerGovernanceConcurrency
  module_function

  def run
    same_target = verify_same_target_and_decision_races
    overlapping = verify_overlapping_departures
    puts "GOVERNANCE_CONCURRENCY_EVIDENCE=#{JSON.generate(same_target.merge(overlapping))}"
  end

  def verify_same_target_and_decision_races
    brand = create_brand("decision-race")
    owners = 4.times.map { |index| create_owner(brand:, suffix: "decision-#{index}") }
    target = Identity::Infrastructure::Persistence::OwnerIdentityRecord.create!(
      email: "concurrent-target-#{SecureRandom.hex(6)}@example.test",
      display_name: "Concurrent target",
      webauthn_user_handle: WebAuthn.generate_user_id,
      status: "invited"
    )

    proposal_results = race(owners.first(2)) do |owner|
      owner_repository.create_governance_proposal(
        context: owner.fetch(:context),
        brand_id: brand.id,
        action: "add",
        reason: "Concurrent same-target proposal proof",
        target_email: target.email,
        target_display_name: target.display_name
      )
    end
    proposals = Identity::Infrastructure::Persistence::OwnerMembershipProposalRecord.where(
      brand_id: brand.id,
      target_owner_identity_id: target.id
    )
    assert!(proposal_results.count { |result| result.is_a?(Hash) } == 1,
      "exactly one concurrent same-target proposal must succeed")
    assert!(proposal_results.count { |result| conflict?(result) } == 1,
      "the duplicate same-target proposal must fail on the database uniqueness boundary")
    assert!(proposals.count == 1, "same-target proposal race created duplicate evidence")

    proposal = proposals.first
    decider = owners.fetch(2)
    decision_results = race([ decider, decider ]) do |owner|
      owner_repository.decide_governance_proposal(
        context: owner.fetch(:context),
        brand_id: brand.id,
        proposal_id: proposal.id,
        decision: "approve",
        reason: "Concurrent immutable decision proof"
      )
    end
    decision_count = Identity::Infrastructure::Persistence::OwnerMembershipDecisionRecord.where(
      proposal_id: proposal.id,
      decider_id: decider.fetch(:owner).id
    ).count
    assert!(decision_results.count { |result| result.is_a?(Hash) } == 1,
      "exactly one concurrent decision must succeed")
    assert!(decision_results.count { |result| conflict?(result) } == 1,
      "the replayed concurrent decision must fail on the immutable actor boundary")
    assert!(decision_count == 1, "decision race created duplicate immutable evidence")

    { same_target_proposals: proposals.count, duplicate_decisions: decision_count }
  end

  def verify_overlapping_departures
    brand = create_brand("departure-race")
    owners = 2.times.map { |index| create_owner(brand:, suffix: "departure-#{index}") }
    proposals = owners.map do |owner|
      owner_repository.create_governance_proposal(
        context: owner.fetch(:context),
        brand_id: brand.id,
        action: "depart",
        reason: "Concurrent continuity proof",
        target_membership_id: owner.fetch(:membership).id
      ).fetch(:proposal)
    end
    now = proposals.map { |proposal| proposal.fetch(:notice_ends_at) }.max + 1.second
    results = race(proposals) do |proposal|
      OwnerGovernanceLifecycle.new.resolve!(proposal.fetch(:id), now:)
    end
    raise results.find { |result| result.is_a?(Exception) } if results.any?(Exception)

    statuses = Identity::Infrastructure::Persistence::OwnerMembershipProposalRecord.where(
      id: proposals.map { |proposal| proposal.fetch(:id) }
    ).order(:id).pluck(:status)
    membership_statuses = Identity::Infrastructure::Persistence::BrandOwnerMembershipRecord.where(
      brand_id: brand.id
    ).order(:id).pluck(:status)
    assert!(statuses.sort == %w[executed superseded],
      "overlapping departures did not serialize to executed plus superseded")
    assert!(membership_statuses.sort == %w[active departed],
      "overlapping departures violated final-Owner continuity")

    { overlapping_departure_proposals: statuses.sort,
      overlapping_departure_memberships: membership_statuses.sort }
  end

  def create_brand(suffix)
    brand_id = SecureRandom.uuid
    organization_id = SecureRandom.uuid
    now = Time.current
    ApplicationRecord.transaction do
      Organization::Infrastructure::Persistence::BrandRecord.insert_all!([ {
        id: brand_id, organization_id:, name: "Concurrency #{suffix}",
        slug: "concurrency-#{suffix}-#{SecureRandom.hex(4)}", platform_status: "active",
        platform_metadata: {}, lock_version: 0, created_at: now, updated_at: now
      } ])
      Organization::Infrastructure::Persistence::OrganizationRecord.insert_all!([ {
        id: organization_id, brand_id:, name: "Concurrency organization #{suffix}",
        platform_status: "active", platform_metadata: {}, lock_version: 0,
        created_at: now, updated_at: now
      } ])
    end
    Organization::Infrastructure::Persistence::BrandRecord.find(brand_id)
  end

  def create_owner(brand:, suffix:)
    owner = Identity::Infrastructure::Persistence::OwnerIdentityRecord.create!(
      email: "concurrent-#{suffix}-#{SecureRandom.hex(4)}@example.test",
      display_name: "Concurrent #{suffix}",
      webauthn_user_handle: WebAuthn.generate_user_id,
      status: "active",
      activated_at: Time.current
    )
    membership = Identity::Infrastructure::Persistence::BrandOwnerMembershipRecord.create!(
      brand_id: brand.id,
      owner_identity_id: owner.id,
      status: "active",
      generation: 1,
      effective_from: Time.current,
      governance_policy_version: Identity::Domain::Policies::EqualOwnerGovernancePolicy::VERSION,
      transition_actor_type: "system",
      transition_actor_id: SecureRandom.uuid
    )
    context = Identity::Application::Contracts::TrustedOwnerContext.__send__(
      :issue,
      owner_identity_id: owner.id,
      session_id: SecureRandom.uuid,
      security_version: owner.security_version
    )
    { owner:, membership:, context: }
  end

  def owner_repository
    BrandOwnerAdministrationRepository.new(
      audit_log: PlatformAdministrationAuditLog.new,
      bank_beneficiary_administration: PaymentComposition.beneficiary_configuration_administration
    )
  end

  def race(inputs)
    ready = Queue.new
    start = Queue.new
    results = Queue.new
    threads = inputs.map do |input|
      Thread.new do
        ApplicationRecord.connection_pool.with_connection do
          ready << true
          start.pop
          results << yield(input)
        rescue StandardError => error
          results << error
        end
      end
    end
    inputs.length.times { ready.pop }
    inputs.length.times { start << true }
    threads.each(&:join)
    inputs.length.times.map { results.pop }
  end

  def assert!(condition, message)
    raise message unless condition
  end

  def conflict?(result)
    result.is_a?(Platform::Administration::Application::Ports::TransactionBoundary::Conflict) ||
      result.is_a?(Identity::Application::OwnerAdministrationErrors::Conflict)
  end
end

VerifyOwnerGovernanceConcurrency.run
