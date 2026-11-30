# frozen_string_literal: true

module AfterFour
  module GateC2
    module HostControls
      module ProvenanceContract
        SHA256 = /\A[0-9a-f]{64}\z/
        DIGEST = /\Asha256:[0-9a-f]{64}\z/
        module_function

        def pending(image_reference:, platform:)
          {
            "schema_version" => "after-four-gate-c2-provenance-evidence-v1",
            "status" => "PENDING_OWNER_TRUST_POLICY_AND_VERIFICATION",
            "image_reference" => image_reference,
            "platform" => platform,
            "platform_manifest_digest" => nil,
            "verifier" => nil,
            "trust_policy" => nil,
            "predicate_type" => nil,
            "signature_bundle_sha256" => nil,
            "attestation_bundle_sha256" => nil,
            "verification_output_sha256" => nil
          }
        end

        def validate_verified!(evidence, expected_image_reference:, expected_platform:, approved_policy:,
                               signature_bundle_bytes:, attestation_bundle_bytes:, verification_output_bytes:)
          keys = %w[
            schema_version status image_reference platform platform_manifest_digest verifier trust_policy
            predicate_type signature_bundle_sha256 attestation_bundle_sha256 verification_output_sha256
          ]
          reject!("PROVENANCE_SCHEMA_INVALID") unless evidence.is_a?(Hash) && evidence.keys == keys
          reject!("PROVENANCE_SCHEMA_INVALID") unless evidence.fetch("schema_version") == "after-four-gate-c2-provenance-evidence-v1"
          reject!("PROVENANCE_STATUS_INVALID") unless evidence.fetch("status") == "VERIFIED"
          reject!("PROVENANCE_IMAGE_MISMATCH") unless evidence.fetch("image_reference") == expected_image_reference
          reject!("PROVENANCE_PLATFORM_MISMATCH") unless evidence.fetch("platform") == expected_platform
          reject!("PROVENANCE_PLATFORM_DIGEST_INVALID") unless evidence.fetch("platform_manifest_digest").match?(DIGEST)
          verifier = evidence.fetch("verifier")
          reject!("PROVENANCE_VERIFIER_INVALID") unless verifier.is_a?(Hash) && verifier.keys == %w[name version binary_sha256]
          reject!("PROVENANCE_VERIFIER_INVALID") unless verifier.fetch("name") == "cosign" && verifier.fetch("version") == "3.1.6" && verifier.fetch("binary_sha256").match?(SHA256)
          policy = evidence.fetch("trust_policy")
          reject!("PROVENANCE_POLICY_MISMATCH") unless policy == approved_policy
          reject!("PROVENANCE_POLICY_INVALID") unless valid_policy?(policy)
          reject!("PROVENANCE_PREDICATE_MISMATCH") unless evidence.fetch("predicate_type") == policy.fetch("predicate_type")
          {
            "signature_bundle_sha256" => signature_bundle_bytes,
            "attestation_bundle_sha256" => attestation_bundle_bytes,
            "verification_output_sha256" => verification_output_bytes
          }.each do |key, bytes|
            reject!("PROVENANCE_EVIDENCE_HASH_INVALID") unless evidence.fetch(key).match?(SHA256)
            reject!("PROVENANCE_EVIDENCE_HASH_MISMATCH") unless Digest::SHA256.hexdigest(bytes) == evidence.fetch(key)
          end
          result = JSON.parse(verification_output_bytes)
          reject!("PROVENANCE_VERIFICATION_FAILED") unless result.fetch("verified") == true
          reject!("PROVENANCE_SUBJECT_MISMATCH") unless result.fetch("subject_digest") == evidence.fetch("platform_manifest_digest")
          reject!("PROVENANCE_SIGNER_MISMATCH") unless result.fetch("certificate_identity") == policy.fetch("certificate_identity")
          reject!("PROVENANCE_ISSUER_MISMATCH") unless result.fetch("certificate_oidc_issuer") == policy.fetch("certificate_oidc_issuer")
          reject!("PROVENANCE_PREDICATE_MISMATCH") unless result.fetch("predicate_type") == policy.fetch("predicate_type")
          true
        rescue JSON::ParserError, KeyError, NoMethodError
          reject!("PROVENANCE_EVIDENCE_INVALID")
        end

        def valid_policy?(policy)
          return false unless policy.is_a?(Hash)
          return false unless policy.keys == %w[certificate_identity certificate_oidc_issuer trusted_root_sha256 predicate_type transparency_required check_claims]
          return false unless policy.values_at("certificate_identity", "certificate_oidc_issuer", "predicate_type").all? { |value| value.is_a?(String) && !value.empty? }
          policy.fetch("trusted_root_sha256").match?(SHA256) && policy.fetch("transparency_required") == true && policy.fetch("check_claims") == true
        end

        def reject!(code)
          raise Failure, code
        end
      end
    end
  end
end
