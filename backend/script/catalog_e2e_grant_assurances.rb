abort("Catalog E2E assurance grant is forbidden in production") if Rails.env.production?

username = ARGV.fetch(0)
user = Identity::Infrastructure::Persistence::UserRecord.find_by!(username:)
session = Identity::Infrastructure::Persistence::AuthenticationSessionRecord
  .where(user_id: user.id, revoked_at: nil)
  .order(created_at: :desc)
  .first!
now = Time.now.utc
action_codes = %w[
  catalog.read
  catalog.category.manage
  catalog.product.manage
  catalog.variant.manage
  catalog.modifier.manage
  catalog.price.manage
  catalog.price.publish
  catalog.branch_assortment.manage
  catalog.branch_menu.publish
  pos.catalog.menu.read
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
    record.expires_at = now + 20.minutes
  end
end

puts "Granted #{action_codes.length} test-only assurances for session #{session.id}"
