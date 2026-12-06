require "rails_helper"

RSpec.describe "Platform notification delivery" do
  NotificationRecord = Platform::Notifications::Infrastructure::Persistence::NotificationRecord
  EmailDeliveryRecord = Platform::Notifications::Infrastructure::Persistence::EmailDeliveryRecord
  DeliveryAttemptRecord = Platform::Notifications::Infrastructure::Persistence::DeliveryAttemptRecord
  SuppressionRecord = Platform::Notifications::Infrastructure::Persistence::SuppressionRecord
  Intent = Platform::Notifications::Domain::NotificationIntent
  EmailMessage = Platform::Notifications::Domain::EmailMessage
  Recipient = Platform::Notifications::Domain::Recipient

  class RecordingEmailProvider
    attr_reader :claims

    def initialize(outcomes: [])
      @outcomes = outcomes
      @claims = []
    end

    def deliver(claim:)
      claims << claim
      outcome = @outcomes.shift
      raise outcome if outcome.is_a?(Exception)

      Platform::Notifications::Application::Contracts::DeliveryReceipt.new(
        provider_message_id: outcome || "provider-message-#{claims.length}"
      )
    end
  end

  let(:store) { Platform::Notifications::Infrastructure::ActiveRecordNotificationStore.new }
  let(:publisher) { Platform::Notifications::Application::PublishNotification.new(store:) }
  let(:occurred_at) { Time.utc(2026, 12, 6, 12) }

  def build_intent(source: "source-event-1", recipient: Recipient.platform_root,
    email: true, token: "sensitive-token")
    Intent.new(
      recipient:,
      source_event_key: source,
      event_type: "platform.root.recovery.initiated",
      category: "root_security",
      severity: "critical",
      title: "Root recovery initiated",
      body: "Root recovery started. No secret is present in this in-app content.",
      action_path: "/platform/administration/audit",
      occurred_at:,
      metadata: { event_reference: source },
      email_message: email ? EmailMessage.new(
        preheader: "Root recovery initiated",
        headline: "Root recovery initiated",
        body_lines: [ "A controlled recovery was initiated." ],
        action_label: "Review recovery",
        action_url: "http://localhost:5173/platform/recovery?token=#{token}",
        event_reference: source
      ) : nil
    )
  end

  it "fixes the Root email destination and rejects any substitute" do
    expect(Recipient.platform_root.email).to eq("dat.tlt.1208@gmail.com")
    expect {
      Recipient.new(kind: "platform_root", reference: "platform-root", email: "other@example.test")
    }.to raise_error(ArgumentError, /fixed/)
  end

  it "persists idempotent in-app content separately from encrypted exact-recipient email payload" do
    first = publisher.call(intent: build_intent)
    replay = publisher.call(intent: build_intent)

    expect(first.created).to be(true)
    expect(replay.created).to be(false)
    expect(replay.notification_id).to eq(first.notification_id)
    expect(NotificationRecord.count).to eq(1)
    expect(EmailDeliveryRecord.count).to eq(1)

    notification = NotificationRecord.first
    delivery = EmailDeliveryRecord.first
    serialized_storage = delivery.attributes.to_json
    expect(notification.body).not_to include("sensitive-token")
    expect(notification.action_path).not_to include("?")
    expect(serialized_storage).not_to include("dat.tlt.1208@gmail.com")
    expect(serialized_storage).not_to include("sensitive-token")

    root_page = store.inbox(
      recipient_kind: "platform_root",
      recipient_reference: "platform-root",
      page_request: Platform::Pagination::Application::PageRequest.new
    )
    other_page = store.inbox(
      recipient_kind: "owner",
      recipient_reference: SecureRandom.uuid,
      page_request: Platform::Pagination::Application::PageRequest.new
    )
    expect(root_page.notifications.length).to eq(1)
    expect(root_page.unread_count).to eq(1)
    expect(other_page.notifications).to be_empty
  end

  it "submits through the provider with one stable idempotency key and records attempt history" do
    published = publisher.call(intent: build_intent)
    provider = RecordingEmailProvider.new
    dispatcher = Platform::Notifications::Application::DispatchEmailDelivery.new(
      store:, provider:, clock: -> { occurred_at }
    )

    expect(dispatcher.call(delivery_id: published.delivery_id)).to eq(:submitted)

    delivery = EmailDeliveryRecord.find(published.delivery_id)
    expect(delivery).to have_attributes(
      status: "submitted",
      attempt_count: 1,
      provider_message_id: "provider-message-1",
      lease_token: nil,
      lease_expires_at: nil
    )
    expect(provider.claims.one?).to be(true)
    expect(provider.claims.first.recipient_email).to eq("dat.tlt.1208@gmail.com")
    expect(provider.claims.first.idempotency_key).to eq(delivery.idempotency_key)
    expect(DeliveryAttemptRecord.first).to have_attributes(outcome: "submitted")
  end

  it "recovers from an uncertain provider outage without regenerating content or duplicating delivery" do
    published = publisher.call(intent: build_intent)
    provider = RecordingEmailProvider.new(outcomes: [
      Platform::Notifications::Application::Errors::ProviderUncertain.new("timeout"),
      "provider-message-replayed"
    ])
    now = occurred_at
    dispatcher = Platform::Notifications::Application::DispatchEmailDelivery.new(
      store:, provider:, clock: -> { now }
    )

    expect(dispatcher.call(delivery_id: published.delivery_id)).to eq(:uncertain)
    expect(dispatcher.call(delivery_id: published.delivery_id)).to eq(:not_due)
    now += 61.seconds
    expect(dispatcher.call(delivery_id: published.delivery_id)).to eq(:submitted)

    delivery = EmailDeliveryRecord.find(published.delivery_id)
    expect(delivery).to have_attributes(status: "submitted", attempt_count: 2)
    expect(provider.claims.map(&:idempotency_key).uniq).to contain_exactly(delivery.idempotency_key)
    expect(NotificationRecord.count).to eq(1)
    expect(EmailDeliveryRecord.count).to eq(1)
    expect(DeliveryAttemptRecord.order(:attempt_number).pluck(:outcome)).to eq(
      %w[uncertain submitted]
    )
  end

  it "applies provider delivery events idempotently and suppresses a bounced exact address" do
    published = publisher.call(intent: build_intent)
    provider = RecordingEmailProvider.new(outcomes: [ "provider-message-1" ])
    dispatcher = Platform::Notifications::Application::DispatchEmailDelivery.new(
      store:, provider:, clock: -> { occurred_at }
    )
    dispatcher.call(delivery_id: published.delivery_id)

    bounced = Platform::Notifications::Application::Contracts::ProviderEvent.new(
      provider: "resend",
      provider_event_id: "webhook-1",
      provider_message_id: "provider-message-1",
      event_type: "email.bounced",
      occurred_at: occurred_at + 1.minute,
      payload_digest: Digest::SHA256.hexdigest("bounce")
    )
    expect(store.apply_provider_event(event: bounced, now: occurred_at + 1.minute)).to eq(:applied)
    expect(store.apply_provider_event(event: bounced, now: occurred_at + 2.minutes)).to eq(:duplicate)
    expect(EmailDeliveryRecord.find(published.delivery_id)).to have_attributes(status: "bounced")
    expect(SuppressionRecord.count).to eq(1)

    second = publisher.call(intent: build_intent(source: "source-event-2"))
    expect(store.claim_delivery(delivery_id: second.delivery_id, now: occurred_at + 3.minutes)).to be_nil
    expect(EmailDeliveryRecord.find(second.delivery_id)).to have_attributes(status: "suppressed")
  end

  it "renders responsive HTML and a meaningful text alternative" do
    rendered = Platform::Notifications::Infrastructure::EmailRenderer.new.render(
      intent: build_intent
    )

    expect(rendered.fetch("html")).to include("viewport", "Root recovery initiated", "Review recovery")
    expect(rendered.fetch("text")).to include("Root recovery initiated", "Review recovery:")
    expect(rendered.fetch("html")).not_to include("{{")
    expect(rendered.fetch("text")).not_to be_empty
  end

  it "relays workforce activation to only the exact activated account" do
    user = create(:identity_user_record, email: "activated-worker@example.test")
    event = Platform::Administration::Infrastructure::Persistence::EventRecord.create!(
      actor_type: "system",
      action: "owner.workforce.invitation_accepted",
      target_type: "workforce_access_invitation",
      target_id: SecureRandom.uuid,
      outcome: "succeeded",
      correlation_id: SecureRandom.uuid,
      policy_version: "owner-administration-v1",
      metadata: { created_user_id: user.id },
      occurred_at:,
      recorded_at: occurred_at
    )

    expect(WorkforceSecurityNotificationRelay.new.call).to eq(1)
    expect(WorkforceSecurityNotificationRelay.new.call).to eq(0)

    notification = NotificationRecord.find_by!(
      source_event_key: "platform-event:#{event.id}"
    )
    expect(notification).to have_attributes(
      recipient_kind: "workforce",
      recipient_reference: user.id,
      event_type: "owner.workforce.invitation_accepted"
    )
    delivery = EmailDeliveryRecord.find_by!(platform_notification_id: notification.id)
    exact_address = Platform::Notifications::Infrastructure::PayloadCipher.new.decrypt(
      delivery.recipient_address_ciphertext
    )
    expect(exact_address).to eq("activated-worker@example.test")
    expect(exact_address).not_to eq("dat.tlt.1208@gmail.com")
  end

  it "reports bounded delivery health without exposing recipients or payloads" do
    published = publisher.call(intent: build_intent)
    EmailDeliveryRecord.find(published.delivery_id).update!(available_at: occurred_at - 3.minutes)
    snapshot = Platform::Notifications::Application::InspectDeliveryHealth.new(
      store:,
      clock: -> { occurred_at }
    ).call

    expect(snapshot.status_counts).to eq("pending" => 1)
    expect(snapshot.overdue_delivery_count).to eq(1)
    expect(snapshot.stale_lease_count).to eq(0)
    expect(snapshot.orphaned_provider_event_count).to eq(0)
    expect(snapshot.active_suppression_count).to eq(0)
    expect(snapshot.oldest_due_at).to eq(occurred_at - 3.minutes)
    expect(snapshot.to_h.to_json).not_to include("dat.tlt.1208@gmail.com", "sensitive-token")
  end
end
