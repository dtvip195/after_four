require "rails_helper"

RSpec.describe Platform::RestoreControl::Domain::EvidenceEnvelope do
  let(:authenticator) do
    Platform::RestoreControl::Infrastructure::HmacProducerAuthenticator.new(
      "security_trust.restore_orchestrator" => "test-only-secret"
    )
  end

  it "binds content integrity and producer provenance to one attempt and generation" do
    attributes = {
      evidence_id: "schema-inventory",
      evidence_type: "inventory_reconciliation",
      attempt_id: "c3d91b64-aa67-47a4-a0e7-00b7ab26087c",
      invocation_id: "0f232a60-55d6-4570-8d2f-0db714ee3884",
      target_generation: "4726d030-bdc4-493b-833a-df3b8730a9ed",
      producer_identity: "security_trust.restore_orchestrator",
      collected_at: Time.utc(2026, 11, 28),
      content: "normalized inventory",
      requirement: "required",
      validation_outcome: "passed",
      tool_metadata: { "tool" => "psql", "version" => "18.7" }
    }
    signature = authenticator.sign(**attributes)
    envelope = described_class.build(**attributes, provenance_signature: signature, authenticator:)

    expect(envelope.content_digest).to eq("28cb70a6bf32facffc862a7f32b2ab5002e2dd664e18ebc788c99e317b0c2c80")
    expect(envelope.verification_result).to eq("verified")
    altered = described_class.build(
      **attributes.merge(content: "altered"), provenance_signature: signature, authenticator:
    )
    expect(altered.verification_result).to eq("failed_provenance")
  end
end
