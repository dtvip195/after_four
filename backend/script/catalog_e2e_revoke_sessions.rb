abort("Catalog E2E Session revocation is forbidden in production") if Rails.env.production?

username = ARGV.fetch(0)
user = Identity::Infrastructure::Persistence::UserRecord.find_by!(username:)
now = Time.now.utc
Identity::Infrastructure::Persistence::AuthenticationSessionRecord
  .where(user_id: user.id, revoked_at: nil)
  .update_all(revoked_at: now, revocation_reason: "playwright-revocation", updated_at: now)

puts "Revoked active test Sessions for #{username}"
