# frozen_string_literal: true

module AfterFour
  module GateC2
    module HostControls
      module AuthorizationBPackage
        REQUEST_KEYS = %w[
          schema_version status request_id preparation_baseline source_commit source_manifest_sha256
          build_context_sha256 condition_contract_sha256 command_contract_sha256 v8_candidate_sha256
          package_b_pre_attestation_ballot_sha256 package_b_post_attestation_ballot_sha256
          base_runner_image_digest base_runner_platform_manifest_digest postgres_image_digest postgres_version
          platform target_image_tag
          evidence_root_token context_materialization_command_template authorization_validation_command_template
          build_command_template required_pre_build_controls required_post_build_controls operation_limit
          required_outputs recorded_exceptions_pending_decision explicitly_not_authorized
        ].freeze
        REQUEST_KEYS_V2 = %w[
          schema_version status request_id preparation_baseline source_commit source_manifest_sha256
          build_context_sha256 condition_contract_sha256 command_contract_sha256 v8_candidate_sha256
          package_b_pre_attestation_ballot_sha256 package_b_post_attestation_ballot_sha256
          base_runner_image_digest base_runner_platform_manifest_digest
          buildkit_frontend_image_digest buildkit_frontend_platform_manifest_digest
          sbom_scanner_image_digest sbom_scanner_platform_manifest_digest sbom_scanner_version
          sbom_scanner_syft_version build_toolchain_identity_sha256
          syft_version syft_binary_sha256 grype_version grype_binary_sha256
          postgres_image_digest postgres_version platform target_image_tag
          evidence_root_token context_materialization_command_template authorization_validation_command_template
          build_command_template required_pre_build_controls required_post_build_controls operation_limit
          required_outputs recorded_exceptions_pending_decision explicitly_not_authorized
        ].freeze
        RECORDED_EXCEPTIONS = [
          "G2-EXC-01 AUTHORIZATION_EXPIRY_REVOCATION_SINGLE_USE: LOCAL_ENFORCEMENT_IMPLEMENTED; NOT_GLOBALLY_AUTHORITATIVE",
          "G2-EXC-02 UPSTREAM_SIGNED_PROVENANCE: UNVERIFIED",
          "G2-EXC-03 HISTORICAL_PRE_POST_WORKTREE_FINGERPRINT: INDETERMINATE; FUTURE_CONTROL_REQUIRED",
          "G2-EXC-04 DOCKER_DEFAULT_BRIDGE: UNATTRIBUTED_CHANGE; FUTURE_BASELINE_REQUIRED",
          "G2-EXC-05 IMAGE_LEVEL_CVE_ANALYSIS: PENDING_SUCCESSOR_IMAGE"
        ].freeze
        IMMUTABLE_VALUES = {
          "condition_contract_sha256" => "b784be0905defe69e29ce49b8f4a492521600ed89d788d9a2192bdb2df0d2ad2",
          "command_contract_sha256" => "5e100651935aa00b5567d48d1acd0ea361693e92e1ac776aa22a92434d9ba884",
          "v8_candidate_sha256" => "a6f0306dbd7d5893784ae2ac194a37582a57ba68d42e8973bf410df571edeb2d",
          "package_b_pre_attestation_ballot_sha256" => "b29e86db316032a9e058f51ec60a1195e7459723db904e891464b9b27529a8dd",
          "package_b_post_attestation_ballot_sha256" => "d0095552185f2b5df071fc51b73a0369dd242f41a7d76348d18e356468d08e41",
          "base_runner_image_digest" => "after-four-b2-topology-c-runner@sha256:51840070159d7b028ff26020879fd55a2a516f0729127e4c27b863899c57769f",
          "base_runner_platform_manifest_digest" => "sha256:9605ee67c719ce9910413d7adeeab9dbabbbb9a2b69caf8c6968d8688a722dcb",
          "postgres_image_digest" => "postgres@sha256:9f4fd4aa918f52ae3d6f3b687f1de90d8f867cd4d520021545a9a50c120eae3b",
          "postgres_version" => "18.7",
          "platform" => "linux/arm64"
        }.freeze
        V2_SUPPLY_CHAIN_VALUES = {
          "buildkit_frontend_image_digest" => "docker/dockerfile:1.7@sha256:a57df69d0ea827fb7266491f2813635de6f17269be881f696fbfdf2d83dda33e",
          "buildkit_frontend_platform_manifest_digest" => "sha256:c8678869a83fab70232869ba24acc1c0be661f4d65135c0eeacb6a8e78420fdd",
          "sbom_scanner_image_digest" => "docker/buildkit-syft-scanner@sha256:873a7458c3c8ac8e32c7b796c10e1600b07b963d2aa000a72a2d97aaaa2d6315",
          "sbom_scanner_platform_manifest_digest" => "sha256:eecdb89c2cd84b80868ea748063edb7225576994dbeac439c6b831092eeb4bff",
          "sbom_scanner_version" => "1.12.1",
          "sbom_scanner_syft_version" => "1.51.0",
          "syft_version" => "1.57.2",
          "syft_binary_sha256" => "a55d46242c69903c31c10fdceb4579a9f712280b6994001949f8ef634558a99f",
          "grype_version" => "0.121.3",
          "grype_binary_sha256" => "13904166719c73277fe6b1ebc2636063627b802302787f5831ad4a545a9b93ab"
        }.freeze
        IMMUTABLE_ARRAYS = {
          "required_pre_build_controls" => [
            "COMPLETE request-bound worktree fingerprint captured immediately before build",
            "COMPLETE Docker network baseline captured immediately before build",
            "independent validation of exact Authorization B core, delegated envelope, lifecycle and state"
          ],
          "required_post_build_controls" => [
            "unchanged request-bound worktree fingerprint",
            "unchanged Docker network baseline",
            "COMPLETE exact-candidate SBOM and image CVE evidence",
            "digest-bound provenance result or explicit retained exception"
          ],
          "required_outputs" => [
            "authorization decision bytes and SHA-256", "pre-build host/tool/image inventory",
            "materialized SOURCE_SHA256SUMS and BUILD_CONTEXT_IDENTITY.json",
            "complete build log and exact command", "immutable runner RepoDigest and image inspection",
            "SPDX SBOM and SHA-256", "build provenance/attestation export and verification status",
            "dependency audit and image CVE coverage status", "BUILD_EVIDENCE_MANIFEST.sha256",
            "post-build resource inventory",
            "successor execution manifest and candidate generated only from actual outputs"
          ],
          "explicitly_not_authorized" => [
            "starting the successor runner or Gate PostgreSQL containers",
            "creating Gate proof networks, volumes, roles, databases or credentials",
            "SQL, migrations, database proof specs or Gate C2 execution",
            "production, shared or remote infrastructure", "Milestone 2B, runtime activation or deployment"
          ]
        }.freeze
        module_function

        def prepare(build_request_bytes:, expected_build_request_sha256:)
          actual_sha256 = Digest::SHA256.hexdigest(build_request_bytes)
          raise Failure, "BUILD_REQUEST_HASH_MISMATCH" unless actual_sha256 == expected_build_request_sha256
          request = JSON.parse(build_request_bytes)
          validate_request!(request, build_request_bytes)
          decision = {
            "status" => "GATE_C2_SUCCESSOR_BUILD_AUTHORIZED",
            "request_id" => request.fetch("request_id"),
            "build_request_sha256" => actual_sha256,
            "source_commit" => request.fetch("source_commit"),
            "source_manifest_sha256" => request.fetch("source_manifest_sha256"),
            "build_context_sha256" => request.fetch("build_context_sha256")
          }
          decision_bytes = JSON.generate(decision) + "\n"
          {
            "schema_version" => "after-four-gate-c2-authorization-b-review-package-v1",
            "status" => "PENDING_DELEGATED_AUTHORIZATION_B_ISSUANCE",
            "authority" => "NOT_AUTHORIZED",
            "build_request_sha256" => actual_sha256,
            "proposed_decision_bytes" => decision_bytes,
            "proposed_decision_sha256" => Digest::SHA256.hexdigest(decision_bytes),
            "recorded_exceptions_pending_decision" => request.fetch("recorded_exceptions_pending_decision"),
            "scope_boundary" => "Authorization B does not authorize Gate C2 execution"
          }
        rescue JSON::ParserError, KeyError
          raise Failure, "BUILD_REQUEST_SCHEMA_INVALID"
        end

        def validate_request!(request, bytes)
          schema_version = request.fetch("schema_version", nil) if request.is_a?(Hash)
          v2 = schema_version == "after-four-gate-c2-successor-build-request-v2"
          expected_keys = v2 ? REQUEST_KEYS_V2 : REQUEST_KEYS
          valid = request.is_a?(Hash) && request.keys == expected_keys
          valid &&= ["after-four-gate-c2-successor-build-request-v1", "after-four-gate-c2-successor-build-request-v2"].include?(schema_version)
          valid &&= request.fetch("status", nil) == "DELEGATED_AUTHORIZATION_B_REQUIRED"
          valid &&= request.fetch("request_id", nil).is_a?(String) && request.fetch("request_id").match?(/\A[A-Z0-9-]+\z/)
          valid &&= %w[preparation_baseline source_commit].all? { |key| request.fetch(key, nil)&.match?(/\A[0-9a-f]{40}\z/) }
          hash_keys = %w[
            source_manifest_sha256 build_context_sha256 condition_contract_sha256 command_contract_sha256
            v8_candidate_sha256 package_b_pre_attestation_ballot_sha256 package_b_post_attestation_ballot_sha256
          ]
          valid &&= hash_keys.all? do |key|
            request.fetch(key, nil).is_a?(String) && request.fetch(key).match?(/\A[0-9a-f]{64}\z/)
          end
          exceptions = request.fetch("recorded_exceptions_pending_decision", nil)
          valid &&= exceptions == RECORDED_EXCEPTIONS
          valid &&= IMMUTABLE_VALUES.all? { |key, expected| request.fetch(key, nil) == expected }
          if v2
            valid &&= V2_SUPPLY_CHAIN_VALUES.all? { |key, expected| request.fetch(key, nil) == expected }
            valid &&= request.fetch("build_toolchain_identity_sha256", nil)&.match?(/\A[0-9a-f]{64}\z/)
          end
          valid &&= IMMUTABLE_ARRAYS.all? { |key, expected| request.fetch(key, nil) == expected }
          evidence_root = request.fetch("evidence_root_token", nil)
          source_commit = request.fetch("source_commit", "")
          valid &&= evidence_root == "<ABSOLUTE_EVIDENCE_ROOT>"
          context_root = "#{evidence_root}/build-context"
          valid &&= request.fetch("context_materialization_command_template", nil) == [
            "tools/gate_c2/bin/prepare-build-context", "<REPOSITORY_ROOT>", source_commit, context_root
          ]
          authorization_validation_command = [
            "tools/gate_c2/bin/validate-successor-build-decision",
            "docs/research/pos-2a-gate-c2-successor/successor-build-request.json",
            "<EXACT_BUILD_REQUEST_SHA256>", "<BUILD_CONTEXT>"
          ]
          authorization_validation_command << "<BUILD_TOOLCHAIN_IDENTITY_JSON>" if v2
          authorization_validation_command += [
            "<AUTHORIZATION_B_CORE_JSON>", "<EXACT_AUTHORIZATION_B_CORE_SHA256>",
            "<DELEGATED_AUTHORITY_B_DIRECTORY>", "<AUTHORIZATION_STATE>",
            "<VALIDATION_TIME>", "ISSUED"
          ]
          valid &&= request.fetch("authorization_validation_command_template", nil) == authorization_validation_command
          build_number = request.fetch("request_id", "")[/BUILD-(\d+)\z/, 1]
          tag = "after-four-b2-topology-c-successor:gate-c2-successor-build-#{build_number}"
          valid &&= build_number && request.fetch("target_image_tag", nil) == tag
          legacy_build_command = [
            "docker", "buildx", "build", "--platform", "linux/arm64", "--file",
            "<BUILD_CONTEXT>/tools/gate_c2/runner/Dockerfile", "--tag", tag,
            "--build-context",
            "gate-c2-historical-base=oci-layout://<ABSOLUTE_EVIDENCE_ROOT>/historical-base-oci@sha256:51840070159d7b028ff26020879fd55a2a516f0729127e4c27b863899c57769f",
            "--load", "--no-cache", "--pull=false", "--network=none", "--provenance=true", "--sbom=true",
            "<BUILD_CONTEXT>"
          ]
          v2_build_command = legacy_build_command[0...-2] + [
            "--attest", "type=sbom,generator=#{V2_SUPPLY_CHAIN_VALUES.fetch('sbom_scanner_image_digest')}",
            "<BUILD_CONTEXT>"
          ]
          v2_build_command.delete("--sbom=true")
          valid &&= request.fetch("build_command_template", nil) == (v2 ? v2_build_command : legacy_build_command)
          valid &&= request.fetch("operation_limit", nil) == "ONE_EXACT_BUILD_AFTER_FRESH_PREFLIGHT_AND_EXACT_DELEGATED_AUTHORIZATION_B"
          array_keys = %w[
            context_materialization_command_template authorization_validation_command_template build_command_template
            required_pre_build_controls required_post_build_controls required_outputs explicitly_not_authorized
          ]
          valid &&= array_keys.all? do |key|
            values = request.fetch(key, nil)
            values.is_a?(Array) && !values.empty? && values.all? { |value| value.is_a?(String) && !value.empty? }
          end
          valid &&= JSON.pretty_generate(request) + "\n" == bytes
          raise Failure, "BUILD_REQUEST_SCHEMA_INVALID" unless valid
        end
      end
    end
  end
end
