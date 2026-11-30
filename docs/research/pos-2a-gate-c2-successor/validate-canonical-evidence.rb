# frozen_string_literal: true

require "digest"
require "json"
require "pathname"

repository_root = Pathname(__dir__).join("../../..").expand_path
$LOAD_PATH.unshift(repository_root.join("tools/gate_c2/host_controls/lib").to_s)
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

generated_wrapper = AfterFour::GateC2::HostControls::AuthorizationBPackage.prepare(
  build_request_bytes: request_bytes,
  expected_build_request_sha256: Digest::SHA256.hexdigest(request_bytes)
)
abort "AUTHORIZATION_B_WRAPPER_MISMATCH" unless wrapper == generated_wrapper

authorization_c = JSON.parse(package_root.join("authorization-c-template.json").binread, allow_duplicate_key: false)
authorization_c_keys = %w[status decision_id attestation_token candidate_sha256 execution_manifest_sha256]
abort "AUTHORIZATION_C_FIELDS_INVALID" unless authorization_c.fetch("proposed_decision_shape").keys == authorization_c_keys
abort "AUTHORITY_STATE_INVALID" unless wrapper.fetch("authority") == "NOT_AUTHORIZED" && authorization_c.fetch("authority") == "NOT_AUTHORIZED"

decision_package = JSON.parse(package_root.join("owner-coordinator-decision-package.json").binread, allow_duplicate_key: false)
expected_ids = %w[
  C2-OWNER-01-LIFECYCLE C2-OWNER-02-POSTGRES-PROVENANCE C2-OWNER-03-HISTORICAL-RUNNER-CUSTODY
  C2-OWNER-04-HISTORICAL-FINGERPRINT C2-OWNER-05-HISTORICAL-DOCKER C2-OWNER-06-SCAN-POLICY
  C2-OWNER-07-AUTHORIZATION-B
]
actual_ids = decision_package.fetch("decisions").map { |entry| entry.fetch("id") }
abort "OWNER_DECISION_IDS_INVALID" unless actual_ids == expected_ids
abort "OWNER_DECISION_STATE_INVALID" unless decision_package.fetch("decisions").all? { |entry| entry.fetch("owner_decision").nil? }
expected_boundary = {
  "authorization_b" => "NOT_GRANTED",
  "successor_image" => "NOT_BUILT",
  "authorization_c" => "NOT_READY",
  "gate_c2" => "NOT_EXECUTED_NO_PASS"
}
abort "AUTHORITY_BOUNDARY_INVALID" unless decision_package.fetch("authority_boundary") == expected_boundary

puts "PASS: #{json_paths.length} JSON files; #{inventory_entries.length} inventory hashes; exact B/C bindings; seven pending decisions; no authority issued"
