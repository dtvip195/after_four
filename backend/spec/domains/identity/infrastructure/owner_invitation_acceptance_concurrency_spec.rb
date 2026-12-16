require "rails_helper"
require Rails.root.join("spec/support/disposable_migration_database")

RSpec.describe "Owner invitation acceptance concurrency", :concurrency do
  self.use_transactional_tests = false

  it "admits exactly one acceptance and records exactly one assignment and audit" do
    assignments_before = Identity::Infrastructure::Persistence::OwnerBrandAssignmentRecord.ids

    DisposableMigrationDatabase.open do |database|
      database.migrate!
      database.with_active_record_connection { exercise_concurrent_acceptance }
    end

    expect(Identity::Infrastructure::Persistence::OwnerBrandAssignmentRecord.ids)
      .to eq(assignments_before)
  end

  def exercise_concurrent_acceptance
    now = Time.utc(2026, 12, 16, 12, 0, 0)
    brand = BrandManagement::Infrastructure::Persistence::BrandRecord.create!(
      name: "Concurrent Acceptance Brand",
      slug: "concurrent-acceptance-#{SecureRandom.hex(4)}",
      platform_status: "active"
    )
    owner = Identity::Infrastructure::Persistence::OwnerIdentityRecord.create!(
      owner_code: "owner.concurrent.#{SecureRandom.hex(4)}",
      display_name: "Concurrent Owner",
      email: "concurrent-#{SecureRandom.hex(4)}@example.test",
      password: "owner correct horse battery staple",
      password_confirmation: "owner correct horse battery staple",
      password_changed_at: now,
      status: "active",
      activated_at: now
    )
    token = SecureRandom.urlsafe_base64(32)
    invitation = Identity::Infrastructure::Persistence::OwnerInvitationRecord.create!(
      brand_id: brand.id,
      owner_identity_id: owner.id,
      email: owner.email,
      token_digest: Digest::SHA256.hexdigest(token),
      status: "pending",
      invited_by_type: "platform_root",
      invited_by_id: SecureRandom.uuid,
      expires_at: now + 72.hours
    )
    start = Queue.new

    racers = 2.times.map do
      Thread.new do
        ActiveRecord::Base.connection_pool.with_connection do
          start.pop
          OwnerInvitationComposition.acceptance.call(
            token:,
            owner_identifier: owner.owner_code,
            password: "owner correct horse battery staple"
          )
        end
      end
    end
    2.times { start << true }
    results = racers.map(&:value)

    expect(results.map(&:success?)).to contain_exactly(true, false)
    assignment = Identity::Infrastructure::Persistence::OwnerBrandAssignmentRecord
      .find_by!(owner_identity_id: owner.id)
    expect(Identity::Infrastructure::Persistence::OwnerBrandAssignmentRecord
      .where(owner_identity_id: owner.id).count).to eq(1)
    expect(invitation.reload).to have_attributes(status: "accepted", accepted_at: be_present)
    expect(Platform::Administration::Infrastructure::Persistence::EventRecord.where(
      action: "owner.invitation.accepted",
      target_id: assignment.id,
      policy_version: "platform-root-owner-admission-v1"
    ).count).to eq(1)
  ensure
    racers&.each(&:join)
  end
end
