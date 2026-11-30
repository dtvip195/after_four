# frozen_string_literal: true

module AfterFour
  module GateC2
    class ExecutionPackage
      PRE_ATTESTATION_BALLOT = "b29e86db316032a9e058f51ec60a1195e7459723db904e891464b9b27529a8dd"
      POST_ATTESTATION_BALLOT = "d0095552185f2b5df071fc51b73a0369dd242f41a7d76348d18e356468d08e41"
      POSTGRES_IMAGE = "postgres@sha256:9f4fd4aa918f52ae3d6f3b687f1de90d8f867cd4d520021545a9a50c120eae3b"
      APPROVED_EXCEPTIONS = [
        "EXACT_PRE_POST_WORKTREE_FINGERPRINT: INDETERMINATE",
        "DOCKER_DEFAULT_BRIDGE: UNATTRIBUTED_CHANGE",
        "OS_IMAGE_CVE_ANALYSIS: INCOMPLETE",
        "UPSTREAM_SIGNED_PROVENANCE: UNVERIFIED",
        "AUTHORIZATION_EXPIRY_REVOCATION_SINGLE_USE: NOT_IMPLEMENTED_POLICY_LIMITATION"
      ].freeze
      ACTIONS = %w[
        validate_authorization validate_preflight verify_images prepare_resources bootstrap_database_inventory
        run_migration_group run_database_spec_group generate_structure load_structure_target
        compare_normalized_catalogs assemble_evidence finalize_evidence transfer_evidence cleanup_resources
        verify_cleanup
      ].freeze
      CONDITIONS = (1..15).to_h { |number| [ number.to_s, "C#{number.to_s.rjust(2, '0')}" ] }.freeze
      CANDIDATE_KEYS = %w[
        schema_version status decision_id attestation_token execution_manifest_sha256 repository_head
        source_manifest_sha256 build_context_sha256 runner_image_digest postgres_image_digest postgres_version
        sbom_sha256 build_evidence_manifest_sha256 host_orchestrator_version condition_contract_sha256
        command_contract_sha256 package_b_pre_attestation_ballot_sha256
        package_b_post_attestation_ballot_sha256 approved_exceptions
      ].freeze
      MANIFEST_KEYS = %w[
        schema_version status decision_id attestation_token repository_head runner_image_digest
        postgres_image_digest postgres_version platform resources databases roles actions conditions evidence
        limits immutable_inputs
      ].freeze
      SHA256 = /\A[0-9a-f]{64}\z/
      GIT_SHA = /\A[0-9a-f]{40}\z/
      IMAGE_DIGEST = /\A[a-z0-9][a-z0-9._\/-]*@sha256:[0-9a-f]{64}\z/

      attr_reader :candidate, :manifest, :candidate_sha256, :manifest_sha256

      def self.load(candidate_path:, candidate_sha256:, manifest_path:, manifest_sha256:)
        candidate = load_json(candidate_path, candidate_sha256, "CANDIDATE")
        manifest = load_json(manifest_path, manifest_sha256, "MANIFEST")
        new(candidate: candidate, manifest: manifest, candidate_sha256: candidate_sha256, manifest_sha256: manifest_sha256)
      end

      def self.load_json(path, expected_sha256, prefix)
        reject!("#{prefix}_SHA256_INVALID") unless expected_sha256.is_a?(String) && expected_sha256.match?(SHA256)
        pathname = Pathname.new(path)
        reject!("#{prefix}_PATH_INVALID") if pathname.symlink? || !pathname.file?
        bytes = pathname.binread
        reject!("#{prefix}_HASH_MISMATCH") unless Digest::SHA256.hexdigest(bytes) == expected_sha256
        data = JSON.parse(bytes)
        reject!("#{prefix}_OBJECT_INVALID") unless data.is_a?(Hash)
        reject!("#{prefix}_CANONICAL_JSON_INVALID") unless bytes == JSON.generate(data) + "\n"
        data
      rescue JSON::ParserError, EncodingError
        reject!("#{prefix}_JSON_INVALID")
      end

      def self.reject!(code)
        raise Failure.new(code, "Gate C2 execution package rejected", 10)
      end

      def initialize(candidate:, manifest:, candidate_sha256:, manifest_sha256:)
        @candidate = candidate.freeze
        @manifest = manifest.freeze
        @candidate_sha256 = candidate_sha256
        @manifest_sha256 = manifest_sha256
        validate!
      end

      def repository_head = candidate.fetch("repository_head")
      def runner_image_digest = candidate.fetch("runner_image_digest")
      def postgres_image_digest = candidate.fetch("postgres_image_digest")

      def authorization(decision_bytes:, decision_sha256:)
        validator = DecisionValidator.new(
          decision_id: candidate.fetch("decision_id"),
          attestation_token: candidate.fetch("attestation_token"),
          candidate_sha256: candidate_sha256,
          execution_manifest_sha256: manifest_sha256
        )
        BoundDecision.new(validator, decision_bytes, decision_sha256)
      end

      private

      def validate!
        reject!("CANDIDATE_KEYS_INVALID") unless candidate.keys == CANDIDATE_KEYS
        reject!("MANIFEST_KEYS_INVALID") unless manifest.keys == MANIFEST_KEYS
        reject!("CANDIDATE_STATUS_INVALID") unless candidate.fetch("status") == "OWNER_DECISION_REQUIRED"
        reject!("MANIFEST_STATUS_INVALID") unless manifest.fetch("status") == "READY_FOR_OWNER_DECISION"
        reject!("CANDIDATE_MANIFEST_STALE") unless candidate.fetch("execution_manifest_sha256") == manifest_sha256
        %w[decision_id attestation_token repository_head runner_image_digest postgres_image_digest postgres_version].each do |key|
          reject!("PACKAGE_BINDING_MISMATCH") unless candidate.fetch(key) == manifest.fetch(key)
        end
        reject!("PACKAGE_HEAD_INVALID") unless repository_head.match?(GIT_SHA)
        reject!("RUNNER_IMAGE_INVALID") unless runner_image_digest.match?(IMAGE_DIGEST)
        reject!("POSTGRES_IMAGE_INVALID") unless postgres_image_digest == POSTGRES_IMAGE
        reject!("POSTGRES_VERSION_INVALID") unless candidate.fetch("postgres_version") == "18.7"
        reject!("CANDIDATE_BALLOT_INVALID") unless candidate.fetch("package_b_pre_attestation_ballot_sha256") == PRE_ATTESTATION_BALLOT
        reject!("CANDIDATE_BALLOT_INVALID") unless candidate.fetch("package_b_post_attestation_ballot_sha256") == POST_ATTESTATION_BALLOT
        reject!("CANDIDATE_EXCEPTIONS_INVALID") unless candidate.fetch("approved_exceptions") == APPROVED_EXCEPTIONS
        candidate.each do |key, value|
          next unless key.end_with?("_sha256") && key != "execution_manifest_sha256"
          reject!("CANDIDATE_HASH_INVALID") unless value.is_a?(String) && value.match?(SHA256)
        end
        reject!("MANIFEST_ACTIONS_INVALID") unless manifest.fetch("actions") == ACTIONS
        reject!("MANIFEST_CONDITIONS_INVALID") unless manifest.fetch("conditions") == CONDITIONS
      end

      def reject!(code) = self.class.reject!(code)

      class BoundDecision
        def initialize(validator, bytes, sha256)
          @validator = validator
          @bytes = bytes
          @sha256 = sha256
        end

        def validate!
          @validator.validate!(bytes: @bytes, sha256: @sha256)
        end
      end
    end
  end
end
