abort("POS frontend E2E assurance grant is forbidden in production") if Rails.env.production?

username = ARGV.fetch(0)
user = Identity::Infrastructure::Persistence::UserRecord.find_by!(username:)
session = Identity::Infrastructure::Persistence::AuthenticationSessionRecord
  .where(user_id: user.id, revoked_at: nil)
  .order(created_at: :desc)
  .first!
now = Time.now.utc
action_codes = %w[
  identity.session.mfa
  pos.catalog.menu.read
  pos.catalog.availability.read
  pos.catalog.availability.manage
  pos.orders.read
  pos.orders.create
  pos.orders.update
  pos.orders.confirm
  pos.payments.read
  pos.payments.cash.confirm
  pos.payments.evidence.submit
  pos.payments.bank.observe
  pos.payments.review.read
  pos.payments.reconciliation.approve
  pos.payments.refund.request
  pos.payments.refund.approve
  pos.payments.refund.execute
  pos.cash.sessions.read
  pos.cash.sessions.open
  pos.cash.sessions.count
  pos.cash.sessions.handover
  pos.cash.sessions.close
  pos.cash.sessions.force_close
  pos.cash.discrepancies.dispose
  pos.cash.movements.authorize
  pos.cash.movements.execute
  pos.preparation.dispatch.read
  pos.preparation.work.read
  pos.preparation.work.execute
  pos.preparation.handoff.read
  pos.preparation.handoff.execute
  pos.print_jobs.read
  pos.print_jobs.execute
  pos.orders.exceptions.read
  pos.orders.cancel
  pos.orders.cancel.approve
  pos.orders.exceptions.close
  pos.preparation.remakes.read
  pos.preparation.remakes.request
  pos.preparation.remakes.approve
  pos.preparation.remakes.execute
  pos.reporting.daily_close.read
  pos.reporting.daily_close.prepare
  pos.reporting.daily_close.finalize
]

action_codes.each do |action_code|
  Identity::Infrastructure::Persistence::SessionMfaAssuranceRecord.find_or_create_by!(
    session_id: session.id,
    user_id: user.id,
    organization_id: user.organization_id,
    branch_id: nil,
    action_code:
  ) do |record|
    record.factor_class = "test"
    record.verified_at = now
    record.expires_at = now + 30.minutes
  end
end

puts "Granted #{action_codes.length} POS test-only assurances for session #{session.id}"
