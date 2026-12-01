# frozen_string_literal: true

module AfterFour
  module GateC2
    class ExecutionPackage
      PRE_ATTESTATION_BALLOT = "b29e86db316032a9e058f51ec60a1195e7459723db904e891464b9b27529a8dd"
      POST_ATTESTATION_BALLOT = "d0095552185f2b5df071fc51b73a0369dd242f41a7d76348d18e356468d08e41"
      V8_CANDIDATE = "a6f0306dbd7d5893784ae2ac194a37582a57ba68d42e8973bf410df571edeb2d"
      POSTGRES_IMAGE = "postgres@sha256:9f4fd4aa918f52ae3d6f3b687f1de90d8f867cd4d520021545a9a50c120eae3b"
      RECORDED_EXCEPTIONS = [
        "G2-EXC-01 AUTHORIZATION_EXPIRY_REVOCATION_SINGLE_USE: LOCAL_ENFORCEMENT_IMPLEMENTED; NOT_GLOBALLY_AUTHORITATIVE",
        "G2-EXC-02 UPSTREAM_SIGNED_PROVENANCE: UNVERIFIED",
        "G2-EXC-03 HISTORICAL_PRE_POST_WORKTREE_FINGERPRINT: INDETERMINATE; FUTURE_CONTROL_REQUIRED",
        "G2-EXC-04 DOCKER_DEFAULT_BRIDGE: UNATTRIBUTED_CHANGE; FUTURE_BASELINE_REQUIRED",
        "G2-EXC-05 IMAGE_LEVEL_CVE_ANALYSIS: PENDING_SUCCESSOR_IMAGE"
      ].freeze
      ACTIONS = %w[
        validate_authorization validate_preflight verify_images prepare_resources bootstrap_database_inventory
        run_migration_group run_database_spec_group generate_structure load_structure_target
        compare_normalized_catalogs assemble_evidence finalize_evidence transfer_evidence cleanup_resources
        verify_cleanup
      ].freeze
      CONDITIONS = (1..15).to_h { |number| [ number.to_s, "C#{number.to_s.rjust(2, '0')}" ] }.freeze
      PROOF_POOL_SIZE = 24
      CANDIDATE_KEYS = %w[
        schema_version status decision_id attestation_token execution_manifest_sha256 repository_head
        source_manifest_sha256 build_context_sha256 build_request_sha256 v8_candidate_sha256
        runner_image_digest platform_manifest_digest postgres_image_digest postgres_version
        sbom_sha256 image_scan_evidence_sha256 build_evidence_manifest_sha256 host_orchestrator_version condition_contract_sha256
        command_contract_sha256 package_b_pre_attestation_ballot_sha256
        package_b_post_attestation_ballot_sha256 authorization_b_decision_sha256
        delegation_sha256 delegated_decision_record_sha256 authorization_b_envelope_sha256
        authorization_b_recorded_exceptions
      ].freeze
      MANIFEST_KEYS = %w[
        schema_version status decision_id attestation_token repository_head runner_image_digest
        postgres_image_digest postgres_version platform resources databases roles actions conditions evidence
        limits immutable_inputs
      ].freeze
      RESOURCE_KEYS = %w[
        prefix network postgres_container runner_container postgres_data_volume bootstrap_secret_volume
        runner_secret_volume contract_volume work_volume evidence_volume
      ].freeze
      DATABASE_KEYS = %w[migration spec_control structure pool].freeze
      ROLE_KEYS = %w[bootstrap migration runtime].freeze
      EVIDENCE_KEYS = %w[destination].freeze
      LIMIT_KEYS = %w[command_timeout_seconds execution_timeout_seconds cpus memory_bytes pids].freeze
      IMMUTABLE_INPUT_KEYS = %w[
        source_manifest_sha256 build_context_sha256 build_request_sha256 v8_candidate_sha256
        sbom_sha256 build_evidence_manifest_sha256 image_scan_evidence_sha256 platform_manifest_digest
        delegation_sha256 delegated_decision_record_sha256 authorization_b_envelope_sha256
        host_orchestrator_version condition_contract_sha256 command_contract_sha256
      ].freeze
      SHA256 = /\A[0-9a-f]{64}\z/
      GIT_SHA = /\A[0-9a-f]{40}\z/
      IMAGE_DIGEST = /\A[a-z0-9][a-z0-9._\/-]*@sha256:[0-9a-f]{64}\z/
      RESOURCE_NAME = /\A[a-z0-9][a-z0-9_.-]{0,62}\z/
      DATABASE_NAME = /\A[a-z][a-z0-9_]{0,62}\z/
      ROLE_NAME = DATABASE_NAME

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

      def authorization(
        decision_bytes:, decision_sha256:, delegation_bytes:, delegation_sha256:, revocations_bytes:,
        decision_package_bytes:, decision_package_sha256:, decision_record_bytes:, decision_record_sha256:,
        envelope_bytes:, envelope_sha256:, state_bytes:, image_scan_evidence_bytes:,
        image_scan_evidence_sha256:, validation_time:, expected_state:
      )
        delegation = DelegatedAuthority.validate_delegation!(
          record_bytes: delegation_bytes,
          expected_sha256: delegation_sha256,
          revocations_bytes: revocations_bytes,
          validation_time: validation_time
        )
        DelegatedAuthority.validate_decisions!(
          delegation: delegation,
          delegation_sha256: delegation_sha256,
          decision_package_bytes: decision_package_bytes,
          expected_decision_package_sha256: decision_package_sha256,
          decision_record_bytes: decision_record_bytes,
          expected_decision_record_sha256: decision_record_sha256
        )
        reject!("IMAGE_SCAN_EVIDENCE_HASH_MISMATCH") unless
          image_scan_evidence_sha256 == candidate.fetch("image_scan_evidence_sha256") &&
            Digest::SHA256.hexdigest(image_scan_evidence_bytes) == image_scan_evidence_sha256
        validator = DecisionValidator.new(
          decision_id: candidate.fetch("decision_id"),
          attestation_token: candidate.fetch("attestation_token"),
          candidate_sha256: candidate_sha256,
          execution_manifest_sha256: manifest_sha256
        )
        delegated_validator = lambda do
          DelegatedAuthority.validate_authorization_c!(
            delegation: delegation,
            delegation_sha256: delegation_sha256,
            decision_record_sha256: decision_record_sha256,
            package: self,
            core_decision_bytes: decision_bytes,
            core_decision_sha256: decision_sha256,
            envelope_bytes: envelope_bytes,
            envelope_sha256: envelope_sha256,
            state_bytes: state_bytes,
            validation_time: validation_time,
            expected_state: expected_state
          )
        end
        BoundDecision.new(validator, decision_bytes, decision_sha256, delegated_validator)
      end

      private

      def validate!
        reject!("PACKAGE_HASH_INVALID") unless [candidate_sha256, manifest_sha256].all? { |value| value.match?(SHA256) }
        reject!("CANDIDATE_KEYS_INVALID") unless candidate.keys == CANDIDATE_KEYS
        reject!("MANIFEST_KEYS_INVALID") unless manifest.keys == MANIFEST_KEYS
        reject!("CANDIDATE_STATUS_INVALID") unless candidate.fetch("status") == "AUTHORIZATION_C_REQUIRED"
        reject!("MANIFEST_STATUS_INVALID") unless manifest.fetch("status") == "READY_FOR_AUTHORIZATION_C"
        reject!("CANDIDATE_MANIFEST_STALE") unless candidate.fetch("execution_manifest_sha256") == manifest_sha256
        %w[decision_id attestation_token repository_head runner_image_digest postgres_image_digest postgres_version].each do |key|
          reject!("PACKAGE_BINDING_MISMATCH") unless candidate.fetch(key) == manifest.fetch(key)
        end
        reject!("PACKAGE_HEAD_INVALID") unless repository_head.match?(GIT_SHA)
        reject!("RUNNER_IMAGE_INVALID") unless runner_image_digest.match?(IMAGE_DIGEST)
        reject!("PLATFORM_MANIFEST_DIGEST_INVALID") unless candidate.fetch("platform_manifest_digest").match?(/\Asha256:[0-9a-f]{64}\z/)
        reject!("POSTGRES_IMAGE_INVALID") unless postgres_image_digest == POSTGRES_IMAGE
        reject!("POSTGRES_VERSION_INVALID") unless candidate.fetch("postgres_version") == "18.7"
        reject!("CANDIDATE_BALLOT_INVALID") unless candidate.fetch("package_b_pre_attestation_ballot_sha256") == PRE_ATTESTATION_BALLOT
        reject!("CANDIDATE_BALLOT_INVALID") unless candidate.fetch("package_b_post_attestation_ballot_sha256") == POST_ATTESTATION_BALLOT
        reject!("CANDIDATE_V8_INVALID") unless candidate.fetch("v8_candidate_sha256") == V8_CANDIDATE
        reject!("CANDIDATE_AUTHORIZATION_B_INVALID") unless candidate.fetch("authorization_b_decision_sha256").match?(SHA256)
        unless candidate.fetch("authorization_b_recorded_exceptions") == RECORDED_EXCEPTIONS
          reject!("CANDIDATE_EXCEPTIONS_INVALID")
        end
        candidate.each do |key, value|
          next unless key.end_with?("_sha256") && key != "execution_manifest_sha256"
          reject!("CANDIDATE_HASH_INVALID") unless value.is_a?(String) && value.match?(SHA256)
        end
        reject!("MANIFEST_ACTIONS_INVALID") unless manifest.fetch("actions") == ACTIONS
        reject!("MANIFEST_CONDITIONS_INVALID") unless manifest.fetch("conditions") == CONDITIONS
        validate_resources!
        validate_databases!
        validate_roles!
        validate_evidence!
        validate_limits!
        validate_immutable_inputs!
      end

      def validate_resources!
        resources = manifest.fetch("resources")
        reject!("MANIFEST_RESOURCES_INVALID") unless resources.is_a?(Hash) && resources.keys == RESOURCE_KEYS
        reject!("MANIFEST_RESOURCES_INVALID") unless resources.values.all? { |value| value.is_a?(String) && value.match?(RESOURCE_NAME) }
        prefix = resources.fetch("prefix")
        names = resources.except("prefix").values
        reject!("MANIFEST_RESOURCES_INVALID") unless names.uniq.length == names.length
        reject!("MANIFEST_RESOURCES_INVALID") unless names.all? { |name| name.start_with?("#{prefix}-") }
      end

      def validate_databases!
        databases = manifest.fetch("databases")
        reject!("MANIFEST_DATABASES_INVALID") unless databases.is_a?(Hash) && databases.keys == DATABASE_KEYS
        pool = databases.fetch("pool")
        fixed = databases.values_at("migration", "spec_control", "structure")
        reject!("MANIFEST_DATABASES_INVALID") unless pool.is_a?(Array) && !pool.empty?
        names = fixed + pool
        reject!("MANIFEST_DATABASES_INVALID") unless names.all? { |name| name.is_a?(String) && name.match?(DATABASE_NAME) }
        reject!("MANIFEST_DATABASES_INVALID") unless names.uniq.length == names.length
        prefix = manifest.dig("resources", "prefix").tr("-", "_")
        expected_pool = (1..PROOF_POOL_SIZE).map { |number| format("%s_pool_%02d", prefix, number) }
        reject!("MANIFEST_DATABASES_INVALID") unless pool == expected_pool
      end

      def validate_roles!
        roles = manifest.fetch("roles")
        reject!("MANIFEST_ROLES_INVALID") unless roles.is_a?(Hash) && roles.keys == ROLE_KEYS
        names = roles.values
        reject!("MANIFEST_ROLES_INVALID") unless names.all? { |name| name.is_a?(String) && name.match?(ROLE_NAME) }
        reject!("MANIFEST_ROLES_INVALID") unless names.uniq.length == names.length
      end

      def validate_evidence!
        evidence = manifest.fetch("evidence")
        reject!("MANIFEST_EVIDENCE_INVALID") unless evidence.is_a?(Hash) && evidence.keys == EVIDENCE_KEYS
        destination = Pathname.new(evidence.fetch("destination"))
        reject!("MANIFEST_EVIDENCE_INVALID") unless destination.absolute? && destination.cleanpath == destination
      end

      def validate_limits!
        limits = manifest.fetch("limits")
        reject!("MANIFEST_LIMITS_INVALID") unless limits.is_a?(Hash) && limits.keys == LIMIT_KEYS
        reject!("MANIFEST_LIMITS_INVALID") unless limits.values.all? { |value| value.is_a?(Integer) && value.positive? }
        reject!("MANIFEST_LIMITS_INVALID") unless limits.fetch("command_timeout_seconds") <= limits.fetch("execution_timeout_seconds")
      end

      def validate_immutable_inputs!
        inputs = manifest.fetch("immutable_inputs")
        reject!("MANIFEST_IMMUTABLE_INPUTS_INVALID") unless inputs.is_a?(Hash) && inputs.keys == IMMUTABLE_INPUT_KEYS
        IMMUTABLE_INPUT_KEYS.each do |key|
          reject!("MANIFEST_IMMUTABLE_INPUTS_INVALID") unless inputs.fetch(key) == candidate.fetch(key)
        end
      end

      def reject!(code) = self.class.reject!(code)

      class BoundDecision
        def initialize(validator, bytes, sha256, delegated_validator)
          @validator = validator
          @bytes = bytes
          @sha256 = sha256
          @delegated_validator = delegated_validator
        end

        def validate!
          @validator.validate!(bytes: @bytes, sha256: @sha256)
          @delegated_validator.call
        end
      end
    end
  end
end
