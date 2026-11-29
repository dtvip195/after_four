require "rails_helper"

RSpec.describe "Platform audit evidence value objects" do
  it "requires canonical UUID references without normalization" do
    expect do
      Platform::AuditEvidence::Domain::OrganizationReference.new(" NOT-A-UUID ")
    end.to raise_error(ArgumentError, "value must be a canonical UUID")
  end

  it "rejects unstable attempt keys and nested metadata" do
    expect do
      Platform::AuditEvidence::Domain::EventDraft.new(
        stable_attempt_key: " attempt ",
        occurred_at: Time.now.utc,
        target_type: nil,
        target_id: nil,
        correlation_id: nil,
        causation_id: nil,
        outcome: "recorded",
        metadata: { "nested" => {} }
      )
    end.to raise_error(ArgumentError)
  end

  it "keeps accepted metadata immutable" do
    metadata = { "reason" => "manual", "count" => 1, "accepted" => true }
    draft = Platform::AuditEvidence::Domain::EventDraft.new(
      stable_attempt_key: "attempt-1",
      occurred_at: Time.utc(2026, 11, 27),
      target_type: nil,
      target_id: nil,
      correlation_id: nil,
      causation_id: nil,
      outcome: "recorded",
      metadata: metadata
    )

    metadata["reason"] = "changed"

    expect(draft.metadata).to eq("reason" => "manual", "count" => 1, "accepted" => true)
    expect(draft).to be_frozen
    expect(draft.metadata).to be_frozen
  end
end
