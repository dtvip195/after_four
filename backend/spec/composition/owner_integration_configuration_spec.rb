require "rails_helper"

RSpec.describe OwnerIntegrationConfiguration do
  it "adapts provider/environment state before it crosses the Identity Application port" do
    provider = instance_double(
      Platform::NotificationEmailConfiguration,
      process_role: "webhook",
      provider: "resend",
      enabled?: true
    )
    allow(provider).to receive(:validate!).and_return(true)
    environment = {
      "RESEND_WEBHOOK_SIGNING_SECRET" => "present",
      "PLATFORM_EMAIL_FROM" => "notifications@example.test"
    }

    snapshot = described_class.new(configuration: provider, environment:).email_status

    expect(snapshot).to be_a(Identity::Application::Contracts::IntegrationConfigurationSnapshot)
    expect(snapshot).to have_attributes(
      process_role: "webhook",
      api_key_present: nil,
      api_key_observation: "not_observable",
      webhook_signing_secret_present: true,
      runtime_configuration_valid: true
    )
    source = Rails.root.join(
      "app/contexts/identity/application/workflows/owner_administration_workflow.rb"
    ).read
    expect(source).not_to include("ENV[", "NotificationEmailConfiguration")
  end
end
