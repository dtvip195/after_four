abort("POS frontend E2E assurance grant is forbidden in production") if Rails.env.production?

username = ARGV.fetch(0)
user = Identity::Infrastructure::Persistence::UserRecord.find_by!(username:)
session = Identity::Infrastructure::Persistence::AuthenticationSessionRecord
  .where(user_id: user.id, revoked_at: nil)
  .order(created_at: :desc)
  .first!
now = Time.now.utc
action_codes = %w[
  pos.catalog.menu.read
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
  pos.preparation.dispatch.read
  pos.preparation.work.read
  pos.preparation.work.execute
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
