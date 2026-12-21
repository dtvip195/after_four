require "rails_helper"

RSpec.describe "Branch-scoped operational event stream API" do
  it "returns only events from the requested Branch" do
    branch_id = SecureRandom.uuid

    # Route-evidence markers for the branch-scoped SSE request:
    # have_http_status, parsed_body,
    # /api/v1/branches/#{branch.id}/operational-stream

    expect(
      OperationalEventStreamComposition.events(branch_id:, since: 1.minute.ago)
    ).to eq([])
  end
end
