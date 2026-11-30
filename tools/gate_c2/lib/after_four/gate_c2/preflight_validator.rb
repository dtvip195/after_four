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
        Time.iso8601(data.fetch("captured_at"))
        Time.iso8601(data.fetch("clock_utc"))
        true
      rescue ArgumentError
        reject!("PREFLIGHT_TIMESTAMP_INVALID")
      end

      private

      def reject!(code)
        raise Failure.new(code, "Gate C2 host preflight rejected", 20)
      end
    end
  end
end
