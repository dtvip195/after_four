require "json"

abort "Platform Administration E2E support requires the test environment" unless Rails.env.test?

case ARGV.fetch(0, "seed")
when "seed"
  if Identity::Infrastructure::Persistence::PlatformRootIdentityRecord.exists?
    abort "Platform Root already exists; use a fresh disposable E2E database"
  end

  result = PlatformRootIdentityComposition.authentication_use_case.call(
    operation: :issue_bootstrap,
    email: "root-e2e@example.test",
    display_name: "Platform Root E2E"
  )
  abort "Platform Root bootstrap seed failed" unless result.success?

  puts "E2E_PLATFORM_FIXTURE=#{JSON.generate({
    bootstrap_token: result.payload.fetch(:bootstrap_token),
    root_email: "root-e2e@example.test",
    owner_email: "owner-e2e@example.test"
  })}"
when "expire-root-sessions"
  now = Time.current
  Identity::Infrastructure::Persistence::PlatformRootAuthenticationSessionRecord
    .where(revoked_at: nil)
    .update_all(idle_expires_at: 1.minute.ago, updated_at: now)
  puts "E2E_PLATFORM_ROOT_SESSIONS_EXPIRED=true"
when "authorize-root-recovery"
  input = JSON.parse($stdin.read)
  recovery_codes = input.fetch("recovery_codes")
  abort "Root recovery E2E requires exactly two offline codes" unless recovery_codes.is_a?(Array) &&
    recovery_codes.length == 2

  authentication = PlatformRootIdentityComposition.authentication_use_case
  initiated = authentication.call(
    operation: :initiate_recovery,
    recovery_code: recovery_codes.fetch(0),
    reason: "E2E total-factor-loss recovery drill"
  )
  abort "Platform Root recovery initiation failed" unless initiated.success?

  request_id = initiated.payload.fetch(:recovery_request_id)
  approved = authentication.call(
    operation: :approve_recovery,
    request_id:,
    recovery_code: recovery_codes.fetch(1)
  )
  abort "Platform Root recovery approval failed" unless approved.success?

  # Unit and integration specs prove the positive delay. This test-only support path advances
  # the already approved request so the browser test can exercise the complete enrollment UI.
  Identity::Infrastructure::Persistence::PlatformRootRecoveryRequestRecord
    .find(request_id)
    .update_columns(available_at: 1.second.ago, updated_at: Time.current)

  authorized = authentication.call(
    operation: :authorize_recovery,
    request_id:,
    initiating_code: recovery_codes.fetch(0),
    approving_code: recovery_codes.fetch(1)
  )
  abort "Platform Root recovery authorization failed" unless authorized.success?

  puts "E2E_ROOT_RECOVERY=#{JSON.generate({
    enrollment_token: authorized.payload.fetch(:enrollment_token)
  })}"
when "advance-governance"
  input = JSON.parse($stdin.read)
  action = input.fetch("action")
  abort "Unsupported governance action" unless %w[add depart remove].include?(action)

  proposal = Identity::Infrastructure::Persistence::OwnerMembershipProposalRecord
    .where(action:).order(created_at: :desc).first
  abort "Governance proposal was not found" unless proposal
  abort "Governance proposal is not scheduled" unless proposal.status == "scheduled"

  execution_time = [ proposal.notice_ends_at, proposal.execution_due_at ].compact.max + 1.second
  result = OwnerGovernanceLifecycle.new.resolve!(proposal, now: execution_time)
  payload = {
    proposal_id: result.proposal.id,
    status: result.proposal.status
  }
  payload[:delivery_token] = result.delivery_token if result.delivery_token
  puts "E2E_GOVERNANCE_ADVANCE=#{JSON.generate(payload)}"
else
  abort "Unknown Platform Administration E2E operation"
end
