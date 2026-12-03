require "rails_helper"

RSpec.describe Platform::BackgroundJobs::Infrastructure::IntegrationProbeJob do
  include ActiveJob::TestHelper

  let(:probe_id) { "11111111-1111-4111-8111-111111111111" }

  it "enqueues through Active Job with only a primitive durable identifier" do
    expect { described_class.perform_later(probe_id) }
      .to have_enqueued_job(described_class).with(probe_id).on_queue("platform_low")

    serialized = described_class.new(probe_id).serialize
    expect(serialized.fetch("arguments")).to eq([ probe_id ])
    expect { JSON.generate(serialized) }.not_to raise_error
  end

  it "executes without business or persistence effects" do
    expect(described_class.perform_now(probe_id)).to eq(probe_id)
  end

  it "bounds Sidekiq retry and retained backtrace data" do
    expect(described_class.get_sidekiq_options).to include("retry" => 3, "backtrace" => 5)
  end

  it "fails closed for a malformed probe identifier" do
    expect { described_class.perform_now("not-a-uuid") }
      .to raise_error(ArgumentError, /probe_id/)
  end
end
