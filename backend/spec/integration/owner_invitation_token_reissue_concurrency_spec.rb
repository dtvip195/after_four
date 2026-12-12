require "rails_helper"

RSpec.describe "Owner invitation token reissue concurrency", :concurrency do
  self.use_transactional_tests = false

  it "commits exactly one of two concurrent rotations" do
    root = Identity::Infrastructure::Persistence::PlatformRootIdentityRecord.create!(
      singleton_key: 1,
      email: "reissue-concurrency-root@example.test",
      display_name: "Reissue concurrency Root",
      webauthn_user_handle: WebAuthn.generate_user_id,
      status: "active",
      activated_at: Time.current
    )
    organization = create(:organization_record)
    brand = create(:brand_record, organization:)
    context = Identity::Application::Contracts::TrustedPlatformContext.__send__(
      :issue,
      root_identity_id: root.id,
      session_id: SecureRandom.uuid,
      security_version: root.security_version
    )
    repository = PlatformAdministrationRepository.new
    issued = repository.invite_initial_owner(
      context:,
      brand_id: brand.id,
      email: "reissue-concurrency-owner@example.test",
      display_name: "Reissue concurrency Owner"
    )
    invitation_id = issued.dig(:invitation, :id)
    owner_identity_id = issued.dig(:invitation, :owner_identity_id)
    ready = Queue.new
    start = Queue.new

    threads = 2.times.map do |index|
      Thread.new do
        ActiveRecord::Base.connection_pool.with_connection do
          ready << true
          start.pop
          begin
            PlatformAdministrationRepository.new.reissue_owner_invitation_token(
              context:,
              id: invitation_id,
              brand_id: brand.id,
              owner_identity_id:,
              reason: "Concurrent replacement request #{index}",
              step_up_assurance_reference: SecureRandom.uuid
            )
          rescue Platform::Administration::Application::Errors::Conflict => error
            error
          end
        end
      end
    end
    2.times { ready.pop }
    2.times { start << true }
    outcomes = threads.map(&:value)

    expect(outcomes.count { |outcome| outcome.is_a?(Hash) }).to eq(1)
    expect(outcomes.count { |outcome| outcome.is_a?(Platform::Administration::Application::Errors::Conflict) }).to eq(1)
    invitation = Identity::Infrastructure::Persistence::OwnerInvitationRecord.find(invitation_id)
    expect(invitation).to have_attributes(status: "pending", token_generation: 2)
    expect(Platform::Administration::Infrastructure::Persistence::EventRecord.where(
      action: "platform.owner.invitation_token_reissued", target_id: invitation.id
    ).count).to eq(1)
    delivery = Platform::Notifications::Infrastructure::Persistence::EmailDeliveryRecord.joins(:notification).find_by!(
      platform_notifications: { event_type: "owner.invitation.issued", metadata: { "event_reference" => invitation.id } }
    )
    expect(delivery.status).to eq("superseded")
  ensure
    cleanup_reissue_fixture(
      root_id: root&.id,
      organization_id: organization&.id,
      brand_id: brand&.id,
      invitation_id: invitation_id,
      owner_identity_id: owner_identity_id
    )
  end

  def cleanup_reissue_fixture(root_id:, organization_id:, brand_id:, invitation_id:, owner_identity_id:)
    return unless invitation_id

    connection = ActiveRecord::Base.connection
    connection.execute("ALTER TABLE platform_administration_events DISABLE TRIGGER platform_administration_events_immutable")
    connection.execute("ALTER TABLE brand_owner_memberships DISABLE TRIGGER brand_owner_memberships_protect_history")
    connection.execute("ALTER TABLE organizations DISABLE TRIGGER ALL")
    connection.execute("ALTER TABLE brands DISABLE TRIGGER ALL")
    notification_ids = Platform::Notifications::Infrastructure::Persistence::NotificationRecord
      .where("metadata->>'event_reference' = ?", invitation_id.to_s).pluck(:id)
    Platform::Notifications::Infrastructure::Persistence::EmailDeliveryRecord
      .where(platform_notification_id: notification_ids).delete_all
    Platform::Notifications::Infrastructure::Persistence::NotificationRecord.where(id: notification_ids).delete_all
    Platform::Administration::Infrastructure::Persistence::EventRecord.where(
      target_id: invitation_id
    ).delete_all
    Identity::Infrastructure::Persistence::BrandOwnerMembershipRecord.where(
      owner_invitation_id: invitation_id
    ).delete_all
    Identity::Infrastructure::Persistence::OwnerInvitationRecord.where(id: invitation_id).delete_all
    Identity::Infrastructure::Persistence::OwnerIdentityRecord.where(id: owner_identity_id).delete_all
    ActiveRecord::Base.transaction do
      ActiveRecord::Base.connection.execute("SET CONSTRAINTS ALL DEFERRED")
      Organization::Infrastructure::Persistence::BrandRecord.where(id: brand_id).delete_all
      Organization::Infrastructure::Persistence::OrganizationRecord.where(id: organization_id).delete_all
    end
    Identity::Infrastructure::Persistence::PlatformRootIdentityRecord.where(id: root_id).delete_all
  ensure
    connection&.execute("ALTER TABLE brand_owner_memberships ENABLE TRIGGER brand_owner_memberships_protect_history")
    connection&.execute("ALTER TABLE platform_administration_events ENABLE TRIGGER platform_administration_events_immutable")
    connection&.execute("ALTER TABLE organizations ENABLE TRIGGER ALL")
    connection&.execute("ALTER TABLE brands ENABLE TRIGGER ALL")
  end
end
