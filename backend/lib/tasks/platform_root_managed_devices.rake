require "digest"

namespace :platform_root do
  namespace :devices do
    desc "Register a pending Platform Root managed-device identity from the private edge"
    task register: :environment do
      identity = ENV.fetch("PLATFORM_ROOT_DEVICE_IDENTITY")
      label = ENV.fetch("PLATFORM_ROOT_DEVICE_LABEL").strip
      platform = ENV.fetch("PLATFORM_ROOT_DEVICE_PLATFORM")
      abort "Device label is required" if label.empty?
      unless %w[windows_server macos other_managed].include?(platform)
        abort "Device platform must be windows_server, macos, or other_managed"
      end
      digest = Digest::SHA256.hexdigest(identity)
      now = Time.current
      record = Identity::Infrastructure::Persistence::PlatformRootManagedDeviceRecord.create!(
        identity_digest: digest,
        label: label.first(120),
        platform:,
        status: "pending",
        registered_at: now,
        created_at: now,
        updated_at: now
      )
      puts "Pending managed device registered: #{record.id}"
    ensure
      identity = nil
    end

    desc "Approve a previously registered Platform Root managed device"
    task approve: :environment do
      id = ENV.fetch("PLATFORM_ROOT_MANAGED_DEVICE_ID")
      record = Identity::Infrastructure::Persistence::PlatformRootManagedDeviceRecord.lock.find(id)
      abort "Only a pending managed device can be approved" unless record.status == "pending"
      record.update!(status: "active", approved_at: Time.current)
      puts "Managed device approved: #{record.id}"
    end

    desc "Revoke a Platform Root managed device and every session bound to it"
    task revoke: :environment do
      id = ENV.fetch("PLATFORM_ROOT_MANAGED_DEVICE_ID")
      reason = ENV.fetch("PLATFORM_ROOT_DEVICE_REVOCATION_REASON").strip.first(500)
      abort "Revocation reason is required" if reason.empty?
      now = Time.current
      ApplicationRecord.transaction do
        record = Identity::Infrastructure::Persistence::PlatformRootManagedDeviceRecord.lock.find(id)
        abort "Managed device is already revoked" if record.status == "revoked"
        record.update!(status: "revoked", revoked_at: now, revocation_reason: reason)
        record.authentication_sessions.where(revoked_at: nil).update_all(
          revoked_at: now,
          revocation_reason: "managed_device_revoked",
          updated_at: now
        )
      end
      puts "Managed device and its active Root sessions revoked: #{id}"
    end
  end
end
