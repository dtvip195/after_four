abort("Catalog E2E Session expiry is forbidden in production") if Rails.env.production?

username = ARGV.fetch(0)
user = Identity::Infrastructure::Persistence::UserRecord.find_by!(username:)
now = Time.now.utc
Identity::Infrastructure::Persistence::AuthenticationSessionRecord
  .where(user_id: user.id, revoked_at: nil)
  .update_all(idle_expires_at: now - 1.second, updated_at: now)

puts "Expired active test Sessions for #{username}"
