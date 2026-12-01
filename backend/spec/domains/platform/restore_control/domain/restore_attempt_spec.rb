require "rails_helper"

RSpec.describe Platform::RestoreControl::Domain::RestoreAttempt do
  subject(:attempt) do
    described_class.start(
      attempt_id: "c3d91b64-aa67-47a4-a0e7-00b7ab26087c",
      invocation_id: "0f232a60-55d6-4570-8d2f-0db714ee3884",
      target_identity: "local.audit.restore",
      target_generation: "4726d030-bdc4-493b-833a-df3b8730a9ed",
      fencing_token: 7,
      restore_class: "structure_sql",
      producer_identity: "security_trust.restore_orchestrator",
      source_artifact: Platform::RestoreControl::Domain::SourceArtifactDescriptor.new(
        kind: "structure_sql", identity: "repository.structure_sql", content_digest: "a" * 64, byte_size: 42
      ),
      target_attestation: Platform::RestoreControl::Domain::TargetGenerationAttestation.new(
        target_identity: "local.audit.restore",
        target_generation: "4726d030-bdc4-493b-833a-df3b8730a9ed",
        environment_identity: "test.restore",
        database_system_identity: "postgres.cluster.test",
        storage_identity: "database.after_four_test",
        postgresql_version: "18.7",
        observer_identity: "restore.spec"
      ),
      evidence_manifest_id: "f44bbca7-9c4c-439f-bcb0-c57dd7655503",
      started_at: Time.utc(2026, 11, 28)
    )
  end

  it "permits only the explicit fail-closed lifecycle" do
    restoring = attempt.begin_restore(at: Time.utc(2026, 11, 28, 0, 1))
    validating = restoring.begin_validation(at: Time.utc(2026, 11, 28, 0, 2))
    completed = validating.complete(at: Time.utc(2026, 11, 28, 0, 3))

    expect([ attempt.state, restoring.state, validating.state, completed.state ]).to eq(
      %i[started restoring validating completed]
    )
    expect { attempt.complete(at: Time.utc(2026, 11, 28, 0, 3)) }
      .to raise_error(Platform::RestoreControl::Domain::InvalidTransition)
    expect(attempt).to be_frozen
  end
end
