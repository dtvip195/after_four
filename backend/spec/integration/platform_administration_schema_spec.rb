require "rails_helper"

RSpec.describe "Platform Administration database integrity" do
  let(:root_class) { Identity::Infrastructure::Persistence::PlatformRootIdentityRecord }
  let(:owner_class) { Identity::Infrastructure::Persistence::OwnerIdentityRecord }
  let(:membership_class) { Identity::Infrastructure::Persistence::BrandOwnerMembershipRecord }
  let(:event_class) { Platform::Administration::Infrastructure::Persistence::EventRecord }

  def create_root
    root_class.create!(
      singleton_key: 1,
      email: "root@example.test",
      display_name: "Root",
      webauthn_user_handle: WebAuthn.generate_user_id,
      status: "active",
      activated_at: Time.current
    )
  end

  it "enforces one distinct Root identity and append-only administration evidence" do
    root = create_root
    expect do
      root_class.create!(
        singleton_key: 1,
        email: "second-root@example.test",
        display_name: "Second Root",
        webauthn_user_handle: WebAuthn.generate_user_id,
        status: "active"
      )
    end.to raise_error(ActiveRecord::RecordNotUnique)

    event = event_class.create!(
      actor_type: "platform_root",
      actor_id: root.id,
      action: "platform.security.tested",
      target_type: "platform_root_identity",
      target_id: root.id,
      outcome: "succeeded",
      correlation_id: SecureRandom.uuid,
      metadata: {},
      occurred_at: Time.current,
      recorded_at: Time.current
    )
    expect { event.update!(outcome: "failed") }.to raise_error(ActiveRecord::StatementInvalid)
    expect { event.delete }.to raise_error(ActiveRecord::StatementInvalid)
  end

  it "prevents every Brand, including a closed Brand, from losing its final active Owner" do
    root = create_root
    brand = create(:brand_record)
    owners = 2.times.map do |index|
      owner = owner_class.create!(
        email: "owner-#{index}@example.test",
        display_name: "Owner #{index}",
        webauthn_user_handle: WebAuthn.generate_user_id,
        status: "active",
        activated_at: Time.current
      )
      membership = membership_class.create!(
        brand_id: brand.id,
        owner_identity_id: owner.id,
        status: "active",
        generation: 1,
        effective_from: Time.current,
        governance_policy_version: "provisional-v1",
        transition_actor_type: "platform_root",
        transition_actor_id: root.id
      )
      [ owner, membership ]
    end

    owners.first.last.update!(
      status: "revoked",
      ended_at: Time.current,
      end_reason: "Test transition",
      transition_actor_type: "platform_root",
      transition_actor_id: root.id
    )
    brand.update!(platform_status: "closed")
    expect do
      owners.last.last.update!(
        status: "revoked",
        ended_at: Time.current,
        end_reason: "Unsafe final transition",
        transition_actor_type: "platform_root",
        transition_actor_id: root.id
      )
    end.to raise_error(ActiveRecord::StatementInvalid, /retain a final active Owner/)
  end
end
