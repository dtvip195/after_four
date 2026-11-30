# frozen_string_literal: true

require_relative "test_helper"

class ProvenanceContractTest < Minitest::Test
  def policy
    {
      "certificate_identity" => "https://issuer.example/workflow",
      "certificate_oidc_issuer" => "https://issuer.example",
      "trusted_root_sha256" => "a" * 64,
      "predicate_type" => "https://slsa.dev/provenance/v1",
      "transparency_required" => true,
      "check_claims" => true
    }
  end

  def evidence(output, signature, attestation)
    {
      "schema_version" => "after-four-gate-c2-provenance-evidence-v1",
      "status" => "VERIFIED",
      "image_reference" => "registry.example/runner@sha256:#{'1' * 64}",
      "platform" => "linux/arm64",
      "platform_manifest_digest" => "sha256:#{'2' * 64}",
      "verifier" => { "name" => "cosign", "version" => "3.1.6", "binary_sha256" => "3" * 64 },
      "trust_policy" => policy,
      "predicate_type" => policy.fetch("predicate_type"),
      "signature_bundle_sha256" => Digest::SHA256.hexdigest(signature),
      "attestation_bundle_sha256" => Digest::SHA256.hexdigest(attestation),
      "verification_output_sha256" => Digest::SHA256.hexdigest(output)
    }
  end

  def test_requires_exact_digest_signer_issuer_policy_and_evidence_bytes
    signature = "signature\n"
    attestation = "attestation\n"
    output = JSON.generate(
      "verified" => true, "subject_digest" => "sha256:#{'2' * 64}",
      "certificate_identity" => policy.fetch("certificate_identity"),
      "certificate_oidc_issuer" => policy.fetch("certificate_oidc_issuer"),
      "predicate_type" => policy.fetch("predicate_type")
    ) + "\n"
    value = evidence(output, signature, attestation)
    args = {
      expected_image_reference: value.fetch("image_reference"), expected_platform: "linux/arm64",
      approved_policy: policy, signature_bundle_bytes: signature,
      attestation_bundle_bytes: attestation, verification_output_bytes: output
    }
    assert AfterFour::GateC2::HostControls::ProvenanceContract.validate_verified!(value, **args)

    wrong_signer_output = output.sub(policy.fetch("certificate_identity"), "https://wrong.example")
    wrong = evidence(wrong_signer_output, signature, attestation)
    error = assert_raises(AfterFour::GateC2::HostControls::Failure) do
      AfterFour::GateC2::HostControls::ProvenanceContract.validate_verified!(
        wrong, **args.merge(verification_output_bytes: wrong_signer_output)
      )
    end
    assert_equal "PROVENANCE_SIGNER_MISMATCH", error.code

    error = assert_raises(AfterFour::GateC2::HostControls::Failure) do
      AfterFour::GateC2::HostControls::ProvenanceContract.validate_verified!(
        value, **args.merge(attestation_bundle_bytes: "tampered")
      )
    end
    assert_equal "PROVENANCE_EVIDENCE_HASH_MISMATCH", error.code
  end
end
