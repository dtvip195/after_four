# frozen_string_literal: true

require "digest"
require "json"
require "pathname"
require_relative "owner-decision-record"

repository_root = Pathname(__dir__).join("../../..").expand_path
$LOAD_PATH.unshift(repository_root.join("tools/gate_c2/lib").to_s)
$LOAD_PATH.unshift(repository_root.join("tools/gate_c2/host_controls/lib").to_s)
require "after_four/gate_c2"
require "after_four/gate_c2/host_controls"

package_root = repository_root.join("docs/research/pos-2a-gate-c2-successor")
json_paths = package_root.glob("*.json").sort
json_paths.each { |path| JSON.parse(path.binread, allow_duplicate_key: false) }

inventory = JSON.parse(package_root.join("artifact-inventory.json").binread, allow_duplicate_key: false)
inventory_entries = inventory.fetch("artifacts") + inventory.fetch("implementation_artifacts")
inventory_entries.each do |entry|
  path = repository_root.join(entry.fetch("path"))
  abort "INVENTORY_HASH_MISMATCH: #{entry.fetch('path')}" unless Digest::SHA256.file(path).hexdigest == entry.fetch("sha256")
end

request_bytes = package_root.join("successor-build-request.json").binread
request = JSON.parse(request_bytes, allow_duplicate_key: false)
abort "BUILD_REQUEST_NEWLINE_INVALID" unless request_bytes.end_with?("\n") && !request_bytes.end_with?("\n\n")
active_source = inventory.values_at("source_commit", "source_manifest_sha256", "build_context_sha256")
abort "BUILD_REQUEST_SOURCE_MISMATCH" unless request.values_at("source_commit", "source_manifest_sha256", "build_context_sha256") == active_source

wrapper = JSON.parse(package_root.join("authorization-b-review-package.json").binread, allow_duplicate_key: false)
decision_bytes = wrapper.fetch("proposed_decision_bytes")
decision = JSON.parse(decision_bytes, allow_duplicate_key: false)
authorization_b_keys = %w[status request_id build_request_sha256 source_commit source_manifest_sha256 build_context_sha256]
abort "AUTHORIZATION_B_FIELDS_INVALID" unless decision.keys == authorization_b_keys
abort "AUTHORIZATION_B_NEWLINE_INVALID" unless decision_bytes.end_with?("\n") && !decision_bytes.end_with?("\n\n")
abort "AUTHORIZATION_B_HASH_MISMATCH" unless Digest::SHA256.hexdigest(decision_bytes) == wrapper.fetch("proposed_decision_sha256")
abort "BUILD_REQUEST_HASH_MISMATCH" unless Digest::SHA256.hexdigest(request_bytes) == wrapper.fetch("build_request_sha256")
abort "AUTHORIZATION_B_SOURCE_MISMATCH" unless decision.values_at("source_commit", "source_manifest_sha256", "build_context_sha256") == active_source
abort "AUTHORIZATION_B_CORE_ARTIFACT_MISMATCH" unless package_root.join("authorization-b-core.json").binread == decision_bytes

generated_wrapper = AfterFour::GateC2::HostControls::AuthorizationBPackage.prepare(
  build_request_bytes: request_bytes,
  expected_build_request_sha256: Digest::SHA256.hexdigest(request_bytes)
)
abort "AUTHORIZATION_B_WRAPPER_MISMATCH" unless wrapper == generated_wrapper

authorization_c = JSON.parse(package_root.join("authorization-c-template.json").binread, allow_duplicate_key: false)
authorization_c_keys = %w[status decision_id attestation_token candidate_sha256 execution_manifest_sha256]
abort "AUTHORIZATION_C_FIELDS_INVALID" unless authorization_c.fetch("proposed_decision_shape").keys == authorization_c_keys
abort "AUTHORITY_STATE_INVALID" unless wrapper.fetch("authority") == "NOT_AUTHORIZED" && authorization_c.fetch("authority") == "NOT_AUTHORIZED"

decision_package_bytes = package_root.join("owner-coordinator-decision-package.json").binread
decision_package = JSON.parse(decision_package_bytes, allow_duplicate_key: false)
expected_ids = %w[
  C2-OWNER-01-LIFECYCLE C2-OWNER-02-POSTGRES-PROVENANCE C2-OWNER-03-HISTORICAL-RUNNER-CUSTODY
  C2-OWNER-04-HISTORICAL-FINGERPRINT C2-OWNER-05-HISTORICAL-DOCKER C2-OWNER-06-SCAN-POLICY
  C2-OWNER-07-AUTHORIZATION-B
]
actual_ids = decision_package.fetch("decisions").map { |entry| entry.fetch("id") }
abort "OWNER_DECISION_IDS_INVALID" unless actual_ids == expected_ids
abort "OWNER_DECISION_STATE_INVALID" unless decision_package.fetch("decisions").all? { |entry| entry.fetch("owner_decision").nil? }
abort "OWNER_DECISION_PACKAGE_SCHEMA_INVALID" unless decision_package.fetch("schema_version") == "after-four-gate-c2-owner-coordinator-decision-package-v2"
expected_boundary = {
  "authorization_b" => "NOT_GRANTED",
  "successor_image" => "NOT_BUILT",
  "authorization_c" => "NOT_READY",
  "gate_c2" => "NOT_EXECUTED_NO_PASS"
}
abort "AUTHORITY_BOUNDARY_INVALID" unless decision_package.fetch("authority_boundary") == expected_boundary

decision_package_sha256 = Digest::SHA256.hexdigest(decision_package_bytes)
decision_record_template_bytes = package_root.join("owner-decision-record-template.json").binread
expected_decision_record_template = AfterFour::GateC2::OwnerDecisionRecord.prepare(
  decision_package_bytes: decision_package_bytes,
  expected_decision_package_sha256: decision_package_sha256
)
expected_decision_record_template_bytes = JSON.pretty_generate(expected_decision_record_template) + "\n"
abort "OWNER_DECISION_RECORD_TEMPLATE_MISMATCH" unless decision_record_template_bytes == expected_decision_record_template_bytes

decision_readiness = AfterFour::GateC2::OwnerDecisionRecord.assess(
  decision_package_bytes: decision_package_bytes,
  expected_decision_package_sha256: decision_package_sha256,
  decision_record_bytes: decision_record_template_bytes
)
expected_readiness = {
  "technical_status" => "TECHNICAL_PACKAGE_VALIDATED",
  "owner_decision_status" => "OWNER_DECISIONS_PENDING",
  "authorization_b_readiness" => "OWNER_DECISIONS_PENDING",
  "authority" => "NOT_AUTHORIZED",
  "pending_decision_ids" => expected_ids,
  "blocking_decision_ids" => [],
  "separate_authorization_b_still_required" => true
}
abort "OWNER_DECISION_READINESS_INVALID" unless decision_readiness == expected_readiness

delegation_bytes = package_root.join("delegation.json").binread
delegation_sha256 = Digest::SHA256.hexdigest(delegation_bytes)
delegation = AfterFour::GateC2::DelegatedAuthority.validate_delegation!(
  record_bytes: delegation_bytes,
  expected_sha256: delegation_sha256,
  revocations_bytes: package_root.join("delegation-revocations.json").binread,
  validation_time: "2026-12-01T12:30:00+09:00"
)
delegated_package_bytes = package_root.join("delegated-decision-package.json").binread
delegated_package_sha256 = Digest::SHA256.hexdigest(delegated_package_bytes)
delegated_record_bytes = package_root.join("delegated-decision-record.json").binread
delegated_record_sha256 = Digest::SHA256.hexdigest(delegated_record_bytes)
delegated_record = AfterFour::GateC2::DelegatedAuthority.validate_decisions!(
  delegation: delegation,
  delegation_sha256: delegation_sha256,
  decision_package_bytes: delegated_package_bytes,
  expected_decision_package_sha256: delegated_package_sha256,
  decision_record_bytes: delegated_record_bytes,
  expected_decision_record_sha256: delegated_record_sha256
)
abort "DELEGATED_DECISION_COUNT_INVALID" unless delegated_record.fetch("decisions").length == 7

authorization_state = JSON.parse(package_root.join("authorization-state-initial.json").binread, allow_duplicate_key: false)
abort "INITIAL_AUTHORIZATION_STATE_INVALID" unless authorization_state.fetch("entries").empty?
abort "DELEGATED_PACKAGE_NOT_AUTHORIZATION" unless
  JSON.parse(delegated_package_bytes, allow_duplicate_key: false).fetch("authority") == "NOT_AUTHORIZATION"

scan_asset_bytes = package_root.join("scan-asset-manifest.json").binread
scan_assets = JSON.parse(scan_asset_bytes, allow_duplicate_key: false)
abort "SCAN_ASSET_MANIFEST_INVALID" unless
  scan_assets.fetch("schema_version") == "after-four-gate-c2-scan-asset-manifest-v1" &&
    scan_assets.fetch("status") == "PINNED_BINARY_ASSETS_VERIFIED_DATABASE_PENDING_POST_BUILD" &&
    scan_assets.fetch("delegation_sha256") == delegation_sha256 &&
    scan_assets.fetch("decision_record_sha256") == delegated_record_sha256 &&
    scan_assets.fetch("tools").map { |tool| tool.values_at("name", "version", "checksum_match") } == [
      ["syft", "1.57.2", true], ["grype", "0.121.3", true]
    ] && scan_assets.dig("database_policy", "actual_database_identity").nil?
preparation = JSON.parse(package_root.join("preparation-manifest.json").binread, allow_duplicate_key: false)
abort "SCAN_ASSET_PREPARATION_BINDING_INVALID" unless
  preparation.fetch("scan_asset_manifest_sha256") == Digest::SHA256.hexdigest(scan_asset_bytes)

puts "PASS: #{json_paths.length} JSON files; #{inventory_entries.length} inventory hashes; exact B/C bindings; bound null Owner record template; seven delegated decisions; Authorization B separate and not issued by this package"
