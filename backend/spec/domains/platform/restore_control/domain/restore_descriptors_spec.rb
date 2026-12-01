require "rails_helper"

RSpec.describe "Restore source and target descriptors" do
  it "creates canonical immutable descriptors and a stable plan fingerprint" do
    source = Platform::RestoreControl::Domain::SourceArtifactDescriptor.new(
      kind: "logical_archive",
      identity: "backup.daily.2026-12-01",
      content_digest: "a" * 64,
      byte_size: 1_024
    )
    target = Platform::RestoreControl::Domain::TargetGenerationAttestation.new(
      target_identity: "recovery.primary",
      target_generation: "4726d030-bdc4-493b-833a-df3b8730a9ed",
      environment_identity: "local.acceptance",
      database_system_identity: "postgres.cluster.acceptance",
      storage_identity: "volume.restore.42",
      postgresql_version: "18.7",
      observer_identity: "restore.preflight"
    )
    plan = Platform::RestoreControl::Application::RestorePlan.new(
      source_artifact: source,
      target_attestation: target
    )

    expect(Platform::RestoreControl::Application::RestorePlan.from_h(plan.to_h)).to eq(plan)
    expect(plan.fingerprint).to match(/\A[0-9a-f]{64}\z/)
    expect(source).to be_frozen
    expect(target).to be_frozen
  end

  it "rejects a target attestation that is not bound to a canonical generation" do
    expect do
      Platform::RestoreControl::Domain::TargetGenerationAttestation.new(
        target_identity: "recovery.primary",
        target_generation: "not-a-uuid",
        environment_identity: "local.acceptance",
        database_system_identity: "postgres.cluster.acceptance",
        storage_identity: "volume.restore.42",
        postgresql_version: "18.7",
        observer_identity: "restore.preflight"
      )
    end.to raise_error(ArgumentError, /target generation/)
  end
end
