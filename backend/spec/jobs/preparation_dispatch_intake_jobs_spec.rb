require "rails_helper"

RSpec.describe ConsumePreparationDispatchOutboxJob do
  include ActiveJob::TestHelper

  let(:event_id) { "11111111-1111-4111-8111-111111111111" }
  let(:attempt_id) { "22222222-2222-4222-8222-222222222222" }
  let(:lease_token) { "33333333-3333-4333-8333-333333333333" }

  before { clear_enqueued_jobs }
  after { clear_enqueued_jobs }

  it "heartbeats and executes only the fenced Application claim" do
    allow(PreparationComposition).to receive(:heartbeat_dispatch_attempt)
    allow(PreparationComposition).to receive(:accept_dispatch)

    described_class.perform_now(event_id, attempt_id, lease_token)

    expect(PreparationComposition).to have_received(:heartbeat_dispatch_attempt).with(
      attempt_id: attempt_id,
      lease_token: lease_token
    )
    expect(PreparationComposition).to have_received(:accept_dispatch).with(
      outbox_event_id: event_id,
      attempt_id: attempt_id,
      lease_token: lease_token
    )
  end

  it "leaves bounded retry scheduling to the Application recovery policy" do
    failure = Preparation::Application::Errors::DispatchIntakeFailure.new(
      "order_snapshot_unavailable",
      classification: :transient,
      failure_reference: SecureRandom.uuid
    )
    allow(PreparationComposition).to receive(:heartbeat_dispatch_attempt)
    allow(PreparationComposition).to receive(:accept_dispatch).and_raise(failure)

    expect { described_class.perform_now(event_id, attempt_id, lease_token) }.to raise_error(failure)
    expect(enqueued_jobs).to be_empty
  end

  it "does not automatically retry unsupported evidence" do
    failure = Preparation::Application::Errors::DispatchIntakeFailure.new(
      "order_snapshot_unsupported",
      classification: :unsupported,
      failure_reference: SecureRandom.uuid
    )
    allow(PreparationComposition).to receive(:heartbeat_dispatch_attempt)
    allow(PreparationComposition).to receive(:accept_dispatch).and_raise(failure)

    expect { described_class.perform_now(event_id, attempt_id, lease_token) }.to raise_error(failure)
    expect(enqueued_jobs).to be_empty
  end
end
