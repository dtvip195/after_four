require "rails_helper"

RSpec.describe ConsumePreparationDispatchOutboxJob do
  include ActiveJob::TestHelper

  let(:event_id) { "11111111-1111-4111-8111-111111111111" }
  let(:invocation_id) { "22222222-2222-4222-8222-222222222222" }

  before { clear_enqueued_jobs }
  after { clear_enqueued_jobs }

  it "passes a stable per-execution attempt key to the intake composition" do
    allow(PreparationComposition).to receive(:accept_dispatch)

    described_class.perform_now(event_id, invocation_id)

    expect(PreparationComposition).to have_received(:accept_dispatch).with(
      outbox_event_id: event_id,
      system_invocation_id: invocation_id,
      attempt_key: "#{invocation_id}/1"
    )
  end

  it "schedules bounded Active Job retry for transient intake failures" do
    failure = Preparation::Application::Errors::DispatchIntakeFailure.new(
      "order_snapshot_unavailable",
      classification: :transient,
      failure_reference: SecureRandom.uuid
    )
    allow(PreparationComposition).to receive(:accept_dispatch).and_raise(failure)

    expect { described_class.perform_now(event_id, invocation_id) }
      .to have_enqueued_job(described_class).with(event_id, invocation_id)
  end

  it "does not automatically retry unsupported evidence" do
    failure = Preparation::Application::Errors::DispatchIntakeFailure.new(
      "order_snapshot_unsupported",
      classification: :unsupported,
      failure_reference: SecureRandom.uuid
    )
    allow(PreparationComposition).to receive(:accept_dispatch).and_raise(failure)

    expect { described_class.perform_now(event_id, invocation_id) }.to raise_error(failure)
    expect(enqueued_jobs).to be_empty
  end
end
