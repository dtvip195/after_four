# frozen_string_literal: true

module AfterFour
  module GateC2
    module DelegatedAuthority
      WORKSTREAM = "AFTER_FOUR_POS_2A_B2_TOPOLOGY_C_GATE_C2"
      PRINCIPAL_TYPE = "DELEGATED_DECISION_OWNER"
      DELEGATION_KEYS = %w[
        schema_version status delegation_id delegated_principal workstream source lifecycle
        permitted_actions prohibited_actions residual_limitations
      ].freeze
      PRINCIPAL_KEYS = %w[type id display_name].freeze
      SOURCE_KEYS = %w[type reference sha256 authentication].freeze
      LIFECYCLE_KEYS = %w[effective_at expires_at clock_assurance].freeze
      REVOCATION_KEYS = %w[schema_version workstream revoked_delegation_ids recorded_at assurance].freeze
      DECISION_RECORD_KEYS = %w[
        schema_version status workstream delegation_sha256 delegated_principal_id
        decision_package_sha256 bindings decisions
      ].freeze
      DECISION_PACKAGE_KEYS = %w[
        schema_version status authority prepared_at build_source_commit source_manifest_sha256
        build_context_sha256 build_request_sha256 proposed_authorization_b_decision_sha256
        review_wrapper_sha256 decisions authority_boundary
      ].freeze
      DECISION_BINDING_KEYS = %w[
        source_commit source_manifest_sha256 build_context_sha256 build_request_sha256
        proposed_authorization_b_decision_sha256 review_wrapper_sha256
      ].freeze
      DECISION_KEYS = %w[
        sequence decision_id outcome delegated_principal_id delegation_sha256 decided_at
        evidence_sha256 rationale alternatives_considered residual_risks preconditions consequence
        permitted_actions prohibited_actions
      ].freeze
      ACCEPTANCE_OUTCOMES = %w[
        ACCEPT_WITH_RECORDED_LIMITATION
        ACCEPT_UNVERIFIED_PROVENANCE_EXCEPTION
        ACCEPT_HISTORICAL_CUSTODY_EXCEPTION
        ACCEPT_HISTORICAL_LIMITATION_WITH_FRESH_CONTROLS
        ACCEPT_HISTORICAL_LIMITATION_WITH_FRESH_CONTROLS
        APPROVE_RECOMMENDED_SCAN_POLICY_WITH_PINNED_ASSETS_REQUIRED
        PROCEED_TO_SEPARATE_AUTHORIZATION_B_ISSUANCE
      ].freeze
      AUTHORIZATION_STATE_KEYS = %w[schema_version workstream entries assurance].freeze
      AUTHORIZATION_STATE_ENTRY_KEYS = %w[
        authorization_id authorization_type scope_sha256 artifact_sha256 status issued_at
        consumed_at revoked_at
      ].freeze
      AUTHORIZATION_ENVELOPE_KEYS = %w[
        schema_version status authorization_id authorization_type workstream delegation_sha256
        delegated_principal_id decision_record_sha256 issued_at expires_at scope core_decision_sha256
        core_decision issuance_provenance residual_limitations
      ].freeze
      AUTHORIZATION_B_SCOPE_KEYS = %w[
        request_id build_request_sha256 source_commit source_manifest_sha256 build_context_sha256
        operation_limit
      ].freeze
      AUTHORIZATION_C_SCOPE_KEYS = %w[
        candidate_sha256 execution_manifest_sha256 runner_image_digest platform platform_manifest_digest
        build_request_sha256 authorization_b_envelope_sha256 image_scan_evidence_sha256
      ].freeze
      PERMITTED_ACTIONS = %w[
        RECORD_GATE_C2_DECISIONS ISSUE_AUTHORIZATION_B BUILD_SUCCESSOR_IMAGE
        ISSUE_AUTHORIZATION_C EXECUTE_GATE_C2
      ].freeze
      PROHIBITED_ACTIONS = %w[
        IMPERSONATE_OWNER MODIFY_PRODUCTION DELETE_UNRELATED_RESOURCES EXPAND_WORKSTREAM_SCOPE
      ].freeze
      RESIDUAL_LIMITATIONS = [
        "OWNER_SOURCE_IS_HASH_BOUND_BUT_NOT_CRYPTOGRAPHICALLY_AUTHENTICATED",
        "LOCAL_CLOCK_IS_NOT_A_TRUSTED_TIMESTAMP_AUTHORITY",
        "REPOSITORY_STATE_CANNOT_PREVENT_REPLAY_OUTSIDE_THIS_CONTROLLED_WORKSPACE"
      ].freeze
      SHA256 = /\A[0-9a-f]{64}\z/
      IDENTIFIER = /\A[A-Za-z0-9][A-Za-z0-9_-]{0,127}\z/
      module_function

      def validate_delegation!(record_bytes:, expected_sha256:, revocations_bytes:, validation_time:)
        reject!("DELEGATION_SHA256_INVALID") unless expected_sha256.is_a?(String) && expected_sha256.match?(SHA256)
        reject!("DELEGATION_HASH_MISMATCH") unless Digest::SHA256.hexdigest(record_bytes) == expected_sha256
        record = parse_canonical(record_bytes, "DELEGATION")
        revocations = parse_canonical(revocations_bytes, "DELEGATION_REVOCATIONS")
        validate_delegation_shape!(record)
        validate_revocations!(revocations)
        reject!("DELEGATION_REVOKED") if revocations.fetch("revoked_delegation_ids").include?(record.fetch("delegation_id"))

        valid_at = Time.iso8601(validation_time)
        effective_at = Time.iso8601(record.dig("lifecycle", "effective_at"))
        expires_at = Time.iso8601(record.dig("lifecycle", "expires_at"))
        reject!("DELEGATION_LIFECYCLE_INVALID") unless effective_at < expires_at
        reject!("DELEGATION_NOT_EFFECTIVE") if valid_at < effective_at
        reject!("DELEGATION_EXPIRED") if valid_at > expires_at
        record.freeze
      rescue JSON::ParserError, KeyError, TypeError, ArgumentError
        reject!("DELEGATION_INVALID")
      end

      def result(record)
        {
          "status" => "DELEGATION_VALID",
          "delegation_id" => record.fetch("delegation_id"),
          "principal_id" => record.dig("delegated_principal", "id"),
          "workstream" => record.fetch("workstream")
        }
      end

      def validate_decisions!(
        delegation:, delegation_sha256:, decision_package_bytes:, expected_decision_package_sha256:,
        decision_record_bytes:, expected_decision_record_sha256:
      )
        validate_sha256!(decision_package_bytes, expected_decision_package_sha256, "DECISION_PACKAGE")
        validate_sha256!(decision_record_bytes, expected_decision_record_sha256, "DELEGATED_DECISION_RECORD")
        package = parse_canonical_pretty(decision_package_bytes, "DECISION_PACKAGE")
        record = parse_canonical(decision_record_bytes, "DELEGATED_DECISION_RECORD")
        validate_decision_package!(package)
        valid = record.is_a?(Hash) && record.keys == DECISION_RECORD_KEYS
        valid &&= record.fetch("schema_version") == "after-four-gate-c2-delegated-decision-record-v1"
        valid &&= record.fetch("status") == "DELEGATED_DECISIONS_COMPLETE"
        valid &&= record.fetch("workstream") == WORKSTREAM
        valid &&= record.fetch("delegation_sha256") == delegation_sha256
        valid &&= record.fetch("delegated_principal_id") == delegation.dig("delegated_principal", "id")
        valid &&= record.fetch("decision_package_sha256") == expected_decision_package_sha256
        valid &&= valid_decision_bindings?(record.fetch("bindings"), package)
        valid &&= valid_decisions?(record.fetch("decisions"), package, delegation, delegation_sha256)
        reject!("DELEGATED_DECISION_RECORD_INVALID") unless valid
        record.freeze
      rescue JSON::ParserError, KeyError, TypeError, ArgumentError
        reject!("DELEGATED_DECISION_RECORD_INVALID")
      end

      def decision_result(record, sha256)
        {
          "status" => "DELEGATED_DECISIONS_VALID",
          "decision_count" => record.fetch("decisions").length,
          "decision_record_sha256" => sha256
        }
      end

      def issue_authorization_b!(
        delegation:, delegation_sha256:, decision_record:, decision_record_sha256:,
        build_request_bytes:, build_request_sha256:, build_context_root:, core_decision_bytes:,
        core_decision_sha256:, state_bytes:, authorization_id:, issued_at:, expires_at:,
        build_toolchain_identity_bytes: nil
      )
        validate_sha256!(build_request_bytes, build_request_sha256, "BUILD_REQUEST")
        request = parse_canonical_pretty(build_request_bytes, "BUILD_REQUEST")
        build_binding = BuildContextBinding.new(context_root: build_context_root)
        build_binding.validate_request!(request)
        build_binding.validate_toolchain_identity!(request, build_toolchain_identity_bytes)
        BuildDecisionValidator.new(
          request_id: request.fetch("request_id"),
          build_request_sha256: build_request_sha256,
          source_commit: request.fetch("source_commit"),
          source_manifest_sha256: request.fetch("source_manifest_sha256"),
          build_context_sha256: request.fetch("build_context_sha256")
        ).validate!(bytes: core_decision_bytes, sha256: core_decision_sha256)
        reject!("AUTHORIZATION_B_DECISION_BINDING_MISMATCH") unless
          decision_record.fetch("bindings").values_at(
            "source_commit", "source_manifest_sha256", "build_context_sha256", "build_request_sha256",
            "proposed_authorization_b_decision_sha256"
          ) == request.values_at(
            "source_commit", "source_manifest_sha256", "build_context_sha256"
          ) + [build_request_sha256, core_decision_sha256]
        reject!("AUTHORIZATION_B_DECISION_NOT_PROCEED") unless
          decision_record.fetch("decisions").last.fetch("outcome") == "PROCEED_TO_SEPARATE_AUTHORIZATION_B_ISSUANCE"
        validate_authorization_lifecycle!(delegation, issued_at, expires_at)
        reject!("AUTHORIZATION_ID_INVALID") unless authorization_id.is_a?(String) && authorization_id.match?(IDENTIFIER)

        core_decision = parse_canonical(core_decision_bytes, "AUTHORIZATION_B_CORE")
        scope = {
          "request_id" => request.fetch("request_id"),
          "build_request_sha256" => build_request_sha256,
          "source_commit" => request.fetch("source_commit"),
          "source_manifest_sha256" => request.fetch("source_manifest_sha256"),
          "build_context_sha256" => request.fetch("build_context_sha256"),
          "operation_limit" => "ONE_EXACT_BUILD_AFTER_FRESH_PREFLIGHT_AND_EXACT_DELEGATED_AUTHORIZATION_B"
        }
        envelope = {
          "schema_version" => "after-four-gate-c2-delegated-authorization-envelope-v1",
          "status" => "DELEGATED_AUTHORIZATION_B_ISSUED",
          "authorization_id" => authorization_id,
          "authorization_type" => "AUTHORIZATION_B",
          "workstream" => WORKSTREAM,
          "delegation_sha256" => delegation_sha256,
          "delegated_principal_id" => delegation.dig("delegated_principal", "id"),
          "decision_record_sha256" => decision_record_sha256,
          "issued_at" => issued_at,
          "expires_at" => expires_at,
          "scope" => scope,
          "core_decision_sha256" => core_decision_sha256,
          "core_decision" => core_decision,
          "issuance_provenance" => {
            "type" => "DELEGATED_AUTHORITY_CONTRACT",
            "delegation_id" => delegation.fetch("delegation_id"),
            "delegation_source_sha256" => delegation.dig("source", "sha256"),
            "authentication_assurance" => "OWNER_INSTRUCTION_HASH_BOUND_NOT_DIGITALLY_SIGNED"
          },
          "residual_limitations" => delegation.fetch("residual_limitations")
        }
        envelope_bytes = JSON.generate(envelope) + "\n"
        envelope_sha256 = Digest::SHA256.hexdigest(envelope_bytes)
        state = validate_authorization_state!(state_bytes)
        scope_sha256 = build_request_sha256
        duplicate = state.fetch("entries").any? do |entry|
          entry.fetch("authorization_id") == authorization_id ||
            (entry.fetch("authorization_type") == "AUTHORIZATION_B" && entry.fetch("scope_sha256") == scope_sha256)
        end
        reject!("AUTHORIZATION_DUPLICATE_ISSUANCE") if duplicate
        entry = {
          "authorization_id" => authorization_id,
          "authorization_type" => "AUTHORIZATION_B",
          "scope_sha256" => scope_sha256,
          "artifact_sha256" => envelope_sha256,
          "status" => "ISSUED",
          "issued_at" => issued_at,
          "consumed_at" => nil,
          "revoked_at" => nil
        }
        updated_state = state.merge("entries" => state.fetch("entries") + [entry])
        {
          envelope_bytes: envelope_bytes,
          envelope_sha256: envelope_sha256,
          state_bytes: JSON.generate(updated_state) + "\n"
        }
      rescue JSON::ParserError, KeyError, TypeError, ArgumentError
        reject!("AUTHORIZATION_B_ISSUANCE_INVALID")
      end

      def validate_authorization_b!(
        delegation:, delegation_sha256:, decision_record:, decision_record_sha256:,
        build_request:, build_request_sha256:, core_decision_bytes:, core_decision_sha256:,
        envelope_bytes:, envelope_sha256:, state_bytes:, validation_time:, expected_state:
      )
        validate_sha256!(envelope_bytes, envelope_sha256, "AUTHORIZATION_B_ENVELOPE")
        envelope = parse_canonical(envelope_bytes, "AUTHORIZATION_B_ENVELOPE")
        valid = envelope.is_a?(Hash) && envelope.keys == AUTHORIZATION_ENVELOPE_KEYS
        valid &&= envelope.fetch("schema_version") == "after-four-gate-c2-delegated-authorization-envelope-v1"
        valid &&= envelope.fetch("status") == "DELEGATED_AUTHORIZATION_B_ISSUED"
        valid &&= envelope.fetch("authorization_type") == "AUTHORIZATION_B"
        valid &&= envelope.fetch("workstream") == WORKSTREAM
        valid &&= envelope.fetch("delegation_sha256") == delegation_sha256
        valid &&= envelope.fetch("delegated_principal_id") == delegation.dig("delegated_principal", "id")
        valid &&= envelope.fetch("decision_record_sha256") == decision_record_sha256
        valid &&= envelope.fetch("core_decision_sha256") == core_decision_sha256
        valid &&= envelope.fetch("core_decision") == parse_canonical(core_decision_bytes, "AUTHORIZATION_B_CORE")
        valid &&= valid_authorization_b_scope?(envelope.fetch("scope"), build_request, build_request_sha256)
        valid &&= valid_issuance_provenance?(envelope.fetch("issuance_provenance"), delegation)
        valid &&= envelope.fetch("residual_limitations") == delegation.fetch("residual_limitations")
        valid &&= decision_record.fetch("bindings").fetch("build_request_sha256") == build_request_sha256
        valid &&= decision_record.fetch("bindings").fetch("proposed_authorization_b_decision_sha256") == core_decision_sha256
        reject!("AUTHORIZATION_B_ENVELOPE_INVALID") unless valid
        validate_authorization_validation_time!(delegation, envelope, validation_time)
        validate_authorization_state_entry!(
          state_bytes: state_bytes,
          envelope: envelope,
          envelope_sha256: envelope_sha256,
          scope_sha256: build_request_sha256,
          expected_state: expected_state
        )
        true
      rescue JSON::ParserError, KeyError, TypeError, ArgumentError
        reject!("AUTHORIZATION_B_ENVELOPE_INVALID")
      end

      def consume_authorization!(state_bytes:, authorization_id:, artifact_sha256:, consumed_at:)
        Time.iso8601(consumed_at)
        state = validate_authorization_state!(state_bytes)
        index = state.fetch("entries").index do |entry|
          entry.fetch("authorization_id") == authorization_id && entry.fetch("artifact_sha256") == artifact_sha256
        end
        reject!("AUTHORIZATION_STATE_MISMATCH") unless index
        entry = state.fetch("entries").fetch(index)
        reject!("AUTHORIZATION_STATE_MISMATCH") unless entry.fetch("status") == "ISSUED"
        reject!("AUTHORIZATION_STATE_MISMATCH") unless entry.fetch("consumed_at").nil? && entry.fetch("revoked_at").nil?
        consumed = entry.merge("status" => "CONSUMED", "consumed_at" => consumed_at)
        entries = state.fetch("entries").dup
        entries[index] = consumed
        JSON.generate(state.merge("entries" => entries)) + "\n"
      rescue JSON::ParserError, KeyError, TypeError, ArgumentError
        reject!("AUTHORIZATION_STATE_INVALID")
      end

      def issue_authorization_c!(
        delegation:, delegation_sha256:, decision_record:, decision_record_sha256:, package:,
        core_decision_bytes:, core_decision_sha256:, scan_evidence_bytes:, scan_evidence_sha256:,
        state_bytes:, authorization_id:, issued_at:, expires_at:
      )
        validate_authorization_lifecycle!(delegation, issued_at, expires_at)
        reject!("AUTHORIZATION_ID_INVALID") unless authorization_id.is_a?(String) && authorization_id.match?(IDENTIFIER)
        validate_sha256!(scan_evidence_bytes, scan_evidence_sha256, "IMAGE_SCAN_EVIDENCE")
        scan_evidence = parse_canonical_pretty(scan_evidence_bytes, "IMAGE_SCAN_EVIDENCE")
        reject!("AUTHORIZATION_C_SCAN_EVIDENCE_INVALID") unless
          scan_evidence.fetch("schema_version") == "after-four-gate-c2-image-scan-evidence-v4" &&
            scan_evidence.fetch("status") == "COMPLETE" &&
            scan_evidence.fetch("image_digest") == package.runner_image_digest &&
            scan_evidence.fetch("platform") == package.manifest.fetch("platform") &&
            scan_evidence.fetch("platform_manifest_digest") == package.candidate.fetch("platform_manifest_digest") &&
            scan_evidence_sha256 == package.candidate.fetch("image_scan_evidence_sha256")
        DecisionValidator.new(
          decision_id: package.candidate.fetch("decision_id"),
          attestation_token: package.candidate.fetch("attestation_token"),
          candidate_sha256: package.candidate_sha256,
          execution_manifest_sha256: package.manifest_sha256
        ).validate!(bytes: core_decision_bytes, sha256: core_decision_sha256)
        reject!("AUTHORIZATION_C_DELEGATION_BINDING_MISMATCH") unless
          package.candidate.fetch("delegation_sha256") == delegation_sha256 &&
            package.candidate.fetch("delegated_decision_record_sha256") == decision_record_sha256
        state = validate_authorization_state!(state_bytes)
        b_entry = state.fetch("entries").find do |entry|
          entry.fetch("authorization_type") == "AUTHORIZATION_B" &&
            entry.fetch("artifact_sha256") == package.candidate.fetch("authorization_b_envelope_sha256")
        end
        reject!("AUTHORIZATION_C_AUTHORIZATION_B_INVALID") unless
          b_entry && b_entry.fetch("status") == "CONSUMED" && b_entry.fetch("revoked_at").nil?

        core_decision = parse_canonical(core_decision_bytes, "AUTHORIZATION_C_CORE")
        scope = {
          "candidate_sha256" => package.candidate_sha256,
          "execution_manifest_sha256" => package.manifest_sha256,
          "runner_image_digest" => package.runner_image_digest,
          "platform" => package.manifest.fetch("platform"),
          "platform_manifest_digest" => package.candidate.fetch("platform_manifest_digest"),
          "build_request_sha256" => package.candidate.fetch("build_request_sha256"),
          "authorization_b_envelope_sha256" => package.candidate.fetch("authorization_b_envelope_sha256"),
          "image_scan_evidence_sha256" => scan_evidence_sha256
        }
        envelope = {
          "schema_version" => "after-four-gate-c2-delegated-authorization-envelope-v1",
          "status" => "DELEGATED_AUTHORIZATION_C_ISSUED",
          "authorization_id" => authorization_id,
          "authorization_type" => "AUTHORIZATION_C",
          "workstream" => WORKSTREAM,
          "delegation_sha256" => delegation_sha256,
          "delegated_principal_id" => delegation.dig("delegated_principal", "id"),
          "decision_record_sha256" => decision_record_sha256,
          "issued_at" => issued_at,
          "expires_at" => expires_at,
          "scope" => scope,
          "core_decision_sha256" => core_decision_sha256,
          "core_decision" => core_decision,
          "issuance_provenance" => {
            "type" => "DELEGATED_AUTHORITY_CONTRACT",
            "delegation_id" => delegation.fetch("delegation_id"),
            "delegation_source_sha256" => delegation.dig("source", "sha256"),
            "authentication_assurance" => "OWNER_INSTRUCTION_HASH_BOUND_NOT_DIGITALLY_SIGNED"
          },
          "residual_limitations" => delegation.fetch("residual_limitations")
        }
        envelope_bytes = JSON.generate(envelope) + "\n"
        envelope_sha256 = Digest::SHA256.hexdigest(envelope_bytes)
        duplicate = state.fetch("entries").any? do |entry|
          entry.fetch("authorization_id") == authorization_id ||
            (entry.fetch("authorization_type") == "AUTHORIZATION_C" && entry.fetch("scope_sha256") == package.candidate_sha256)
        end
        reject!("AUTHORIZATION_DUPLICATE_ISSUANCE") if duplicate
        entry = {
          "authorization_id" => authorization_id,
          "authorization_type" => "AUTHORIZATION_C",
          "scope_sha256" => package.candidate_sha256,
          "artifact_sha256" => envelope_sha256,
          "status" => "ISSUED",
          "issued_at" => issued_at,
          "consumed_at" => nil,
          "revoked_at" => nil
        }
        updated_state = state.merge("entries" => state.fetch("entries") + [entry])
        {
          envelope_bytes: envelope_bytes,
          envelope_sha256: envelope_sha256,
          state_bytes: JSON.generate(updated_state) + "\n"
        }
      rescue JSON::ParserError, KeyError, TypeError, ArgumentError
        reject!("AUTHORIZATION_C_ISSUANCE_INVALID")
      end

      def validate_authorization_c!(
        delegation:, delegation_sha256:, decision_record_sha256:, package:, core_decision_bytes:,
        core_decision_sha256:, envelope_bytes:, envelope_sha256:, state_bytes:, validation_time:,
        expected_state:
      )
        validate_sha256!(envelope_bytes, envelope_sha256, "AUTHORIZATION_C_ENVELOPE")
        envelope = parse_canonical(envelope_bytes, "AUTHORIZATION_C_ENVELOPE")
        valid = envelope.is_a?(Hash) && envelope.keys == AUTHORIZATION_ENVELOPE_KEYS
        valid &&= envelope.fetch("schema_version") == "after-four-gate-c2-delegated-authorization-envelope-v1"
        valid &&= envelope.fetch("status") == "DELEGATED_AUTHORIZATION_C_ISSUED"
        valid &&= envelope.fetch("authorization_type") == "AUTHORIZATION_C"
        valid &&= envelope.fetch("workstream") == WORKSTREAM
        valid &&= envelope.fetch("delegation_sha256") == delegation_sha256
        valid &&= envelope.fetch("delegated_principal_id") == delegation.dig("delegated_principal", "id")
        valid &&= envelope.fetch("decision_record_sha256") == decision_record_sha256
        valid &&= envelope.fetch("core_decision_sha256") == core_decision_sha256
        valid &&= envelope.fetch("core_decision") == parse_canonical(core_decision_bytes, "AUTHORIZATION_C_CORE")
        valid &&= valid_authorization_c_scope?(envelope.fetch("scope"), package)
        valid &&= valid_issuance_provenance?(envelope.fetch("issuance_provenance"), delegation)
        valid &&= envelope.fetch("residual_limitations") == delegation.fetch("residual_limitations")
        reject!("AUTHORIZATION_C_ENVELOPE_INVALID") unless valid
        DecisionValidator.new(
          decision_id: package.candidate.fetch("decision_id"),
          attestation_token: package.candidate.fetch("attestation_token"),
          candidate_sha256: package.candidate_sha256,
          execution_manifest_sha256: package.manifest_sha256
        ).validate!(bytes: core_decision_bytes, sha256: core_decision_sha256)
        validate_authorization_validation_time!(delegation, envelope, validation_time)
        validate_authorization_state_entry!(
          state_bytes: state_bytes,
          envelope: envelope,
          envelope_sha256: envelope_sha256,
          scope_sha256: package.candidate_sha256,
          expected_state: expected_state
        )
        true
      rescue JSON::ParserError, KeyError, TypeError, ArgumentError
        reject!("AUTHORIZATION_C_ENVELOPE_INVALID")
      end

      def parse_canonical(bytes, prefix)
        value = JSON.parse(bytes, allow_duplicate_key: false)
        reject!("#{prefix}_CANONICAL_JSON_INVALID") unless bytes.b == (JSON.generate(value) + "\n").b
        value
      end
      private_class_method :parse_canonical

      def parse_canonical_pretty(bytes, prefix)
        value = JSON.parse(bytes, allow_duplicate_key: false)
        reject!("#{prefix}_CANONICAL_JSON_INVALID") unless bytes.b == (JSON.pretty_generate(value) + "\n").b
        value
      end
      private_class_method :parse_canonical_pretty

      def validate_sha256!(bytes, expected, prefix)
        reject!("#{prefix}_SHA256_INVALID") unless expected.is_a?(String) && expected.match?(SHA256)
        reject!("#{prefix}_HASH_MISMATCH") unless Digest::SHA256.hexdigest(bytes) == expected
      end
      private_class_method :validate_sha256!

      def valid_decision_bindings?(bindings, package)
        return false unless bindings.is_a?(Hash) && bindings.keys == DECISION_BINDING_KEYS

        bindings == {
          "source_commit" => package.fetch("build_source_commit"),
          "source_manifest_sha256" => package.fetch("source_manifest_sha256"),
          "build_context_sha256" => package.fetch("build_context_sha256"),
          "build_request_sha256" => package.fetch("build_request_sha256"),
          "proposed_authorization_b_decision_sha256" => package.fetch("proposed_authorization_b_decision_sha256"),
          "review_wrapper_sha256" => package.fetch("review_wrapper_sha256")
        }
      end
      private_class_method :valid_decision_bindings?

      def validate_decision_package!(package)
        valid = package.is_a?(Hash) && package.keys == DECISION_PACKAGE_KEYS
        valid &&= package.fetch("schema_version") == "after-four-gate-c2-delegated-decision-package-v1"
        valid &&= package.fetch("status") == "DELEGATED_DECISION_CATALOG"
        valid &&= package.fetch("authority") == "NOT_AUTHORIZATION"
        Time.iso8601(package.fetch("prepared_at")) if valid
        valid &&= package.fetch("build_source_commit").match?(/\A[0-9a-f]{40}\z/)
        %w[
          source_manifest_sha256 build_context_sha256 build_request_sha256
          proposed_authorization_b_decision_sha256 review_wrapper_sha256
        ].each { |key| valid &&= package.fetch(key).match?(SHA256) }
        valid &&= package.fetch("decisions").is_a?(Array) && package.fetch("decisions").length == 7
        valid &&= package.fetch("decisions").all? do |decision|
          decision.is_a?(Hash) && decision.keys == %w[id allowed_outcomes] &&
            decision.fetch("id").is_a?(String) && valid_string_array?(decision.fetch("allowed_outcomes"))
        end
        valid &&= package.fetch("authority_boundary") == {
          "authorization_b" => "SEPARATE_DELEGATED_ISSUANCE_REQUIRED",
          "successor_image" => "NOT_BUILT",
          "authorization_c" => "NOT_READY",
          "gate_c2" => "NOT_EXECUTED_NO_PASS"
        }
        reject!("DECISION_PACKAGE_INVALID") unless valid
      end
      private_class_method :validate_decision_package!

      def valid_decisions?(decisions, package, delegation, delegation_sha256)
        package_decisions = package.fetch("decisions")
        return false unless decisions.is_a?(Array) && decisions.length == package_decisions.length && decisions.length == 7

        decisions.each_with_index.all? do |decision, index|
          package_decision = package_decisions.fetch(index)
          valid = decision.is_a?(Hash) && decision.keys == DECISION_KEYS
          valid &&= decision.fetch("sequence") == index + 1
          valid &&= decision.fetch("decision_id") == package_decision.fetch("id")
          valid &&= package_decision.fetch("allowed_outcomes").include?(decision.fetch("outcome"))
          valid &&= decision.fetch("outcome") == ACCEPTANCE_OUTCOMES.fetch(index)
          valid &&= decision.fetch("delegated_principal_id") == delegation.dig("delegated_principal", "id")
          valid &&= decision.fetch("delegation_sha256") == delegation_sha256
          Time.iso8601(decision.fetch("decided_at")) if valid
          valid &&= valid_string_array?(decision.fetch("evidence_sha256"), sha256: true)
          %w[alternatives_considered residual_risks preconditions permitted_actions prohibited_actions].each do |key|
            valid &&= valid_string_array?(decision.fetch(key))
          end
          valid &&= %w[rationale consequence].all? do |key|
            decision.fetch(key).is_a?(String) && !decision.fetch(key).empty?
          end
          valid
        end
      end
      private_class_method :valid_decisions?

      def valid_string_array?(values, sha256: false)
        values.is_a?(Array) && !values.empty? && values.uniq == values && values.all? do |value|
          value.is_a?(String) && !value.empty? && (!sha256 || value.match?(SHA256))
        end
      end
      private_class_method :valid_string_array?

      def validate_authorization_lifecycle!(delegation, issued_at, expires_at)
        issued = Time.iso8601(issued_at)
        expires = Time.iso8601(expires_at)
        delegation_effective = Time.iso8601(delegation.dig("lifecycle", "effective_at"))
        delegation_expires = Time.iso8601(delegation.dig("lifecycle", "expires_at"))
        valid = delegation_effective <= issued && issued < expires && expires <= delegation_expires
        reject!("AUTHORIZATION_LIFECYCLE_INVALID") unless valid
      end
      private_class_method :validate_authorization_lifecycle!

      def validate_authorization_validation_time!(delegation, envelope, validation_time)
        at = Time.iso8601(validation_time)
        issued = Time.iso8601(envelope.fetch("issued_at"))
        expires = Time.iso8601(envelope.fetch("expires_at"))
        delegation_expires = Time.iso8601(delegation.dig("lifecycle", "expires_at"))
        reject!("AUTHORIZATION_NOT_EFFECTIVE") if at < issued
        reject!("AUTHORIZATION_EXPIRED") if at > expires || at > delegation_expires
      end
      private_class_method :validate_authorization_validation_time!

      def valid_authorization_b_scope?(scope, request, request_sha256)
        scope.is_a?(Hash) && scope.keys == AUTHORIZATION_B_SCOPE_KEYS && scope == {
          "request_id" => request.fetch("request_id"),
          "build_request_sha256" => request_sha256,
          "source_commit" => request.fetch("source_commit"),
          "source_manifest_sha256" => request.fetch("source_manifest_sha256"),
          "build_context_sha256" => request.fetch("build_context_sha256"),
          "operation_limit" => "ONE_EXACT_BUILD_AFTER_FRESH_PREFLIGHT_AND_EXACT_DELEGATED_AUTHORIZATION_B"
        }
      end
      private_class_method :valid_authorization_b_scope?

      def valid_authorization_c_scope?(scope, package)
        scope.is_a?(Hash) && scope.keys == AUTHORIZATION_C_SCOPE_KEYS && scope == {
          "candidate_sha256" => package.candidate_sha256,
          "execution_manifest_sha256" => package.manifest_sha256,
          "runner_image_digest" => package.runner_image_digest,
          "platform" => package.manifest.fetch("platform"),
          "platform_manifest_digest" => package.candidate.fetch("platform_manifest_digest"),
          "build_request_sha256" => package.candidate.fetch("build_request_sha256"),
          "authorization_b_envelope_sha256" => package.candidate.fetch("authorization_b_envelope_sha256"),
          "image_scan_evidence_sha256" => package.candidate.fetch("image_scan_evidence_sha256")
        }
      end
      private_class_method :valid_authorization_c_scope?

      def valid_issuance_provenance?(provenance, delegation)
        provenance == {
          "type" => "DELEGATED_AUTHORITY_CONTRACT",
          "delegation_id" => delegation.fetch("delegation_id"),
          "delegation_source_sha256" => delegation.dig("source", "sha256"),
          "authentication_assurance" => "OWNER_INSTRUCTION_HASH_BOUND_NOT_DIGITALLY_SIGNED"
        }
      end
      private_class_method :valid_issuance_provenance?

      def validate_authorization_state_entry!(state_bytes:, envelope:, envelope_sha256:, scope_sha256:, expected_state:)
        reject!("AUTHORIZATION_STATE_EXPECTATION_INVALID") unless %w[ISSUED CONSUMED].include?(expected_state)
        state = validate_authorization_state!(state_bytes)
        entry = state.fetch("entries").find do |candidate|
          candidate.fetch("authorization_id") == envelope.fetch("authorization_id")
        end
        valid = entry && entry.fetch("authorization_type") == envelope.fetch("authorization_type")
        valid &&= entry.fetch("scope_sha256") == scope_sha256
        valid &&= entry.fetch("artifact_sha256") == envelope_sha256
        valid &&= entry.fetch("status") == expected_state
        valid &&= entry.fetch("revoked_at").nil?
        valid &&= expected_state != "CONSUMED" || !entry.fetch("consumed_at").nil?
        reject!("AUTHORIZATION_STATE_MISMATCH") unless valid
      end
      private_class_method :validate_authorization_state_entry!

      def validate_authorization_state!(bytes)
        state = parse_canonical(bytes, "AUTHORIZATION_STATE")
        valid = state.is_a?(Hash) && state.keys == AUTHORIZATION_STATE_KEYS
        valid &&= state.fetch("schema_version") == "after-four-gate-c2-authorization-state-v1"
        valid &&= state.fetch("workstream") == WORKSTREAM
        valid &&= state.fetch("assurance") == "LOCAL_ATOMIC_LEDGER_NOT_GLOBALLY_AUTHORITATIVE"
        entries = state.fetch("entries")
        valid &&= entries.is_a?(Array)
        valid &&= entries.all? do |entry|
          entry.is_a?(Hash) && entry.keys == AUTHORIZATION_STATE_ENTRY_KEYS &&
            entry.fetch("authorization_id").is_a?(String) && entry.fetch("authorization_id").match?(IDENTIFIER) &&
            %w[AUTHORIZATION_B AUTHORIZATION_C].include?(entry.fetch("authorization_type")) &&
            entry.fetch("scope_sha256").is_a?(String) && entry.fetch("scope_sha256").match?(SHA256) &&
            entry.fetch("artifact_sha256").is_a?(String) && entry.fetch("artifact_sha256").match?(SHA256) &&
            %w[ISSUED CONSUMED REVOKED].include?(entry.fetch("status"))
        end
        valid &&= entries.map { |entry| entry.fetch("authorization_id") }.uniq.length == entries.length
        reject!("AUTHORIZATION_STATE_INVALID") unless valid
        state
      end
      private_class_method :validate_authorization_state!

      def validate_delegation_shape!(record)
        valid = record.is_a?(Hash) && record.keys == DELEGATION_KEYS
        valid &&= record.fetch("schema_version") == "after-four-gate-c2-delegation-v1"
        valid &&= record.fetch("status") == "ACTIVE"
        valid &&= record.fetch("delegation_id").is_a?(String) && record.fetch("delegation_id").match?(IDENTIFIER)
        valid &&= record.fetch("workstream") == WORKSTREAM
        principal = record.fetch("delegated_principal")
        valid &&= principal.is_a?(Hash) && principal.keys == PRINCIPAL_KEYS
        valid &&= principal.fetch("type") == PRINCIPAL_TYPE
        valid &&= principal.fetch("id").is_a?(String) && principal.fetch("id").match?(IDENTIFIER)
        valid &&= principal.fetch("display_name").is_a?(String) && !principal.fetch("display_name").empty?
        source = record.fetch("source")
        valid &&= source.is_a?(Hash) && source.keys == SOURCE_KEYS
        valid &&= source.fetch("type") == "OWNER_PROVIDED_CONVERSATION_INSTRUCTION"
        valid &&= source.fetch("reference").is_a?(String) && !source.fetch("reference").empty?
        valid &&= source.fetch("sha256").is_a?(String) && source.fetch("sha256").match?(SHA256)
        valid &&= source.fetch("authentication") == "REPOSITORY_RECORDED_SHA256_NOT_CRYPTOGRAPHIC_OWNER_SIGNATURE"
        lifecycle = record.fetch("lifecycle")
        valid &&= lifecycle.is_a?(Hash) && lifecycle.keys == LIFECYCLE_KEYS
        valid &&= lifecycle.fetch("clock_assurance") == "LOCAL_SYSTEM_CLOCK_UNATTESTED"
        valid &&= record.fetch("permitted_actions") == PERMITTED_ACTIONS
        valid &&= record.fetch("prohibited_actions") == PROHIBITED_ACTIONS
        valid &&= record.fetch("residual_limitations") == RESIDUAL_LIMITATIONS
        reject!("DELEGATION_SCHEMA_INVALID") unless valid
      end
      private_class_method :validate_delegation_shape!

      def validate_revocations!(revocations)
        valid = revocations.is_a?(Hash) && revocations.keys == REVOCATION_KEYS
        valid &&= revocations.fetch("schema_version") == "after-four-gate-c2-delegation-revocations-v1"
        valid &&= revocations.fetch("workstream") == WORKSTREAM
        ids = revocations.fetch("revoked_delegation_ids")
        valid &&= ids.is_a?(Array) && ids == ids.sort && ids.uniq == ids
        valid &&= ids.all? { |id| id.is_a?(String) && id.match?(IDENTIFIER) }
        valid &&= revocations.fetch("assurance") == "REPOSITORY_CONTROLLED_NOT_EXTERNAL_AUTHORITY"
        Time.iso8601(revocations.fetch("recorded_at")) if valid
        reject!("DELEGATION_REVOCATIONS_INVALID") unless valid
      end
      private_class_method :validate_revocations!

      def reject!(code)
        raise Failure.new(code, "Gate C2 delegated authority rejected", 10)
      end
      private_class_method :reject!
    end
  end
end
