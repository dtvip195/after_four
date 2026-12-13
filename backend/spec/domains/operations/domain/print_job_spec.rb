require "rails_helper"

RSpec.describe Operations::Domain::Aggregates::PrintJob do
  let(:job) do
    described_class.requested(
      id: SecureRandom.uuid,
      branch_id: SecureRandom.uuid,
      source_kind: "customer_receipt",
      source_id: SecureRandom.uuid,
      requested_by_actor_id: SecureRandom.uuid,
      requested_at: Time.utc(2026, 12, 13, 8, 0, 0)
    )
  end

  it "does not treat browser submission as physical print success" do
    job.submit_to_browser(actor_id: SecureRandom.uuid, expected_version: 0, now: Time.current)
    expect(job.status).to eq("submitted_to_browser")
    expect(job.printed?).to be(false)
  end

  it "requires an explicit operator outcome after submission" do
    job.submit_to_browser(actor_id: SecureRandom.uuid, expected_version: 0, now: Time.current)
    job.confirm_output(actor_id: SecureRandom.uuid, expected_version: 1, now: Time.current)
    expect(job.status).to eq("operator_confirmed")
    expect(job.printed?).to be(true)
  end
end
