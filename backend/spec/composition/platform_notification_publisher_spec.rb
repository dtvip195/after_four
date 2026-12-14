require "rails_helper"

RSpec.describe PlatformNotificationPublisher do
  it "places invitation secrets in the URL fragment instead of the server-visible query" do
    recorded = []
    collector = ->(intent:) { recorded << intent }
    configuration = Struct.new(:application_url).new("https://pos.example.test")
    invitation = Struct.new(
      :id, :owner_identity_id, :email, :expires_at, :created_at,
      keyword_init: true
    ).new(
      id: SecureRandom.uuid,
      owner_identity_id: SecureRandom.uuid,
      email: "owner@example.test",
      expires_at: 15.minutes.from_now,
      created_at: Time.current
    )

    described_class.new(publisher: collector, configuration:).owner_invitation(
      invitation:,
      token: "secret+with/slash",
      source_event_key: "invitation:#{invitation.id}"
    )

    action_url = recorded.fetch(0).email_message.action_url
    expect(action_url).to eq(
      "https://pos.example.test/owner/invitation#token=secret%2Bwith%2Fslash"
    )
    expect(action_url).not_to include("?token=")
  end
end
