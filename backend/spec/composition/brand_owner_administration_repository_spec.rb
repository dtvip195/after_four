require "rails_helper"

RSpec.describe BrandOwnerAdministrationRepository do
  it "does not report global email readiness from the webhook process" do
    environment = {
      "PLATFORM_EMAIL_DELIVERY_ENABLED" => "true",
      "PLATFORM_EMAIL_PROCESS_ROLE" => "webhook",
      "RESEND_WEBHOOK_SIGNING_SECRET" => "webhook-secret"
    }
    original = ENV.to_h.slice(*environment.keys, "RESEND_API_KEY")
    environment.each { |name, value| ENV[name] = value }
    ENV.delete("RESEND_API_KEY")

    snapshot = double(
      status_counts: {}, overdue_delivery_count: 0, stale_lease_count: 0,
      orphaned_provider_event_count: 0, active_suppression_count: 0,
      oldest_due_at: nil, observed_at: Time.current
    )
    repository = described_class.allocate
    repository.instance_variable_set(:@notification_health, -> { snapshot })
    integration = repository.integration_status(context: double(
      brand_id: SecureRandom.uuid,
      owner_brand_assignment_id: SecureRandom.uuid
    ))
      .fetch(:integrations).first

    expect(integration.fetch(:status)).to eq("configuration_enabled_worker_unverified")
    expect(integration.dig(:configuration, :process_role)).to eq("webhook")
    expect(integration.dig(:configuration, :api_key_present)).to be_nil
    expect(integration.dig(:configuration, :api_key_observation)).to eq("not_observable")
    expect(integration.dig(:configuration, :webhook_signing_secret_present)).to be(true)
    expect(integration.dig(:configuration, :delivery_worker_readiness))
      .to eq("requires_independent_worker_health_evidence")
  ensure
    environment&.each_key { |name| ENV.delete(name) }
    ENV.delete("RESEND_API_KEY")
    original&.each { |name, value| ENV[name] = value }
  end


  it "uses the target Owner Brand assignment as Branch onboarding authority" do
    brand_id = SecureRandom.uuid
    assignment_id = SecureRandom.uuid
    branch_id = SecureRandom.uuid
    context = double(
      owner_identity_id: SecureRandom.uuid,
      owner_brand_assignment_id: assignment_id,
      brand_id:,
      session_id: SecureRandom.uuid
    )
    profile = {
      onboarding_status: "configuring",
      prerequisites: { "operational_settings_configured" => true }
    }
    onboarding = double
    allow(onboarding).to receive(:configure).and_return(profile)
    transaction_boundary = Object.new
    def transaction_boundary.call(&block) = block.call
    audit_log = double
    expect(audit_log).to receive(:append!).with(hash_including(
      metadata: hash_including(actor_owner_brand_assignment_id: assignment_id)
    ))

    repository = described_class.allocate
    repository.instance_variable_set(:@branch_onboarding, onboarding)
    repository.instance_variable_set(:@transaction_boundary, transaction_boundary)
    repository.instance_variable_set(:@audit_log, audit_log)

    result = repository.configure_branch(
      context:,
      brand_id:,
      id: branch_id,
      settings: { "service_mode" => "counter_service" },
      expected_version: 0
    )

    expect(result).to eq(onboarding: profile)
  end
end
