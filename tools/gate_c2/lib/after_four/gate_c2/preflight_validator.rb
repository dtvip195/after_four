# frozen_string_literal: true

module AfterFour
  module GateC2
    class PreflightValidator
      KEYS = %w[
        schema_version status captured_at os architecture docker_version docker_daemon_id runner_image_digest
        postgres_image_digest postgres_version available_cpus available_memory_bytes available_disk_bytes
        workspace_clean repository_head candidate_sha256 execution_manifest_sha256 tool_versions
        evidence_destination clock_utc filesystem_permissions cleanup_capability conflicts
      ].freeze

      def initialize(package:)
        @package = package
      end

      def validate!(data)
        reject!("PREFLIGHT_OBJECT_INVALID") unless data.is_a?(Hash)
        reject!("PREFLIGHT_KEYS_INVALID") unless data.keys == KEYS
        reject!("PREFLIGHT_SCHEMA_INVALID") unless data.fetch("schema_version") == "after-four-gate-c2-host-preflight-v1"
        reject!("PREFLIGHT_STATUS_INVALID") unless data.fetch("status") == "PASS"
        reject!("PREFLIGHT_CANDIDATE_STALE") unless data.fetch("candidate_sha256") == @package.candidate_sha256
        reject!("PREFLIGHT_MANIFEST_STALE") unless data.fetch("execution_manifest_sha256") == @package.manifest_sha256
        reject!("PREFLIGHT_HEAD_STALE") unless data.fetch("repository_head") == @package.repository_head
        reject!("PREFLIGHT_RUNNER_IMAGE_STALE") unless data.fetch("runner_image_digest") == @package.runner_image_digest
        reject!("PREFLIGHT_POSTGRES_IMAGE_STALE") unless data.fetch("postgres_image_digest") == @package.postgres_image_digest
        reject!("PREFLIGHT_POSTGRES_VERSION_INVALID") unless data.fetch("postgres_version") == "18.7"
        reject!("PREFLIGHT_WORKSPACE_DIRTY") unless data.fetch("workspace_clean") == true
        reject!("PREFLIGHT_FILESYSTEM_INVALID") unless data.fetch("filesystem_permissions") == true
        reject!("PREFLIGHT_CLEANUP_UNAVAILABLE") unless data.fetch("cleanup_capability") == true
        reject!("PREFLIGHT_RESOURCE_CONFLICT") unless data.fetch("conflicts") == []
        reject!("PREFLIGHT_RESOURCE_LIMIT_INVALID") unless %w[available_cpus available_memory_bytes available_disk_bytes].all? { |key| data.fetch(key).is_a?(Integer) && data.fetch(key).positive? }
        limits = @package.manifest.fetch("limits")
        reject!("PREFLIGHT_RESOURCE_LIMIT_INVALID") unless data.fetch("available_cpus") >= limits.fetch("cpus")
        reject!("PREFLIGHT_RESOURCE_LIMIT_INVALID") unless data.fetch("available_memory_bytes") >= limits.fetch("memory_bytes")
        reject!("PREFLIGHT_ARCHITECTURE_INVALID") unless data.fetch("architecture") == @package.manifest.fetch("platform").split("/").last
        reject!("PREFLIGHT_DESTINATION_INVALID") unless data.fetch("evidence_destination") == @package.manifest.dig("evidence", "destination")
        reject!("PREFLIGHT_TOOL_VERSION_INVALID") unless data.fetch("docker_version").is_a?(String) && !data.fetch("docker_version").empty?
        reject!("PREFLIGHT_DAEMON_ID_INVALID") unless data.fetch("docker_daemon_id").is_a?(String) && !data.fetch("docker_daemon_id").empty?
        reject!("PREFLIGHT_TOOL_VERSION_INVALID") unless data.fetch("tool_versions").is_a?(Hash) && %w[docker git ruby].all? { |key| data.fetch("tool_versions").fetch(key).match?(/\S/) }
        captured_at = Time.iso8601(data.fetch("captured_at"))
        clock_utc = Time.iso8601(data.fetch("clock_utc"))
        reject!("PREFLIGHT_CLOCK_INVALID") unless (captured_at - clock_utc).abs <= 5
        true
      rescue ArgumentError, KeyError
        reject!("PREFLIGHT_TIMESTAMP_INVALID")
      end

      private

      def reject!(code)
        raise Failure.new(code, "Gate C2 host preflight rejected", 20)
      end
    end
  end
end
