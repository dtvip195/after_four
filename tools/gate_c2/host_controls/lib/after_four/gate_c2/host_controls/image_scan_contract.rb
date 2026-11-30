# frozen_string_literal: true

module AfterFour
  module GateC2
    module HostControls
      module ImageScanContract
        SHA256 = /\A[0-9a-f]{64}\z/
        IMAGE_DIGEST = /\A[a-z0-9][a-z0-9._\/-]*@sha256:[0-9a-f]{64}\z/
        SEVERITIES = %w[UNKNOWN LOW MEDIUM HIGH CRITICAL].freeze
        module_function

        def pending(platform:, severity_threshold:)
          raise Failure, "IMAGE_SCAN_THRESHOLD_INVALID" unless SEVERITIES.include?(severity_threshold)
          {
            "schema_version" => "after-four-gate-c2-image-scan-evidence-v1",
            "status" => "PENDING_SUCCESSOR_IMAGE",
            "platform" => platform,
            "severity_threshold" => severity_threshold,
            "image_digest" => nil,
            "scanner" => nil,
            "sbom_generator" => nil,
            "vulnerability_database" => nil,
            "scan_configuration_sha256" => nil,
            "raw_report_sha256" => nil,
            "sbom_sha256" => nil,
            "scan_started_at" => nil,
            "scan_completed_at" => nil,
            "findings" => nil,
            "suppressions" => []
          }
        end

        def validate_complete!(evidence, expected_image_digest: nil, expected_platform: nil)
          raise Failure, "IMAGE_SCAN_SCHEMA_INVALID" unless evidence.fetch("schema_version") == "after-four-gate-c2-image-scan-evidence-v1"
          raise Failure, "IMAGE_SCAN_STATUS_INVALID" unless evidence.fetch("status") == "COMPLETE"
          platform = evidence.fetch("platform")
          raise Failure, "IMAGE_SCAN_PLATFORM_INVALID" unless platform.match?(/\Alinux\/[a-z0-9_]+\z/)
          raise Failure, "IMAGE_SCAN_PLATFORM_MISMATCH" if expected_platform && platform != expected_platform
          digest = evidence.fetch("image_digest")
          raise Failure, "IMAGE_SCAN_DIGEST_INVALID" unless digest.match?(IMAGE_DIGEST)
          raise Failure, "IMAGE_SCAN_DIGEST_MISMATCH" if expected_image_digest && digest != expected_image_digest
          scanner = evidence.fetch("scanner")
          sbom_generator = evidence.fetch("sbom_generator")
          database = evidence.fetch("vulnerability_database")
          [scanner, sbom_generator].each do |tool|
            valid_identity = tool.values_at("name", "version").all? { |value| value.is_a?(String) && !value.empty? }
            valid_identity &&= tool.fetch("binary_sha256").match?(SHA256)
            raise Failure, "IMAGE_SCAN_TOOL_INVALID" unless valid_identity
          end
          raise Failure, "IMAGE_SCAN_DATABASE_INVALID" unless database.fetch("identity").match?(/\Asha256:[0-9a-f]{64}\z/)
          Time.iso8601(database.fetch("updated_at"))
          %w[scan_configuration_sha256 raw_report_sha256 sbom_sha256].each do |key|
            raise Failure, "IMAGE_SCAN_EVIDENCE_HASH_INVALID" unless evidence.fetch(key).match?(SHA256)
          end
          started_at = Time.iso8601(evidence.fetch("scan_started_at"))
          completed_at = Time.iso8601(evidence.fetch("scan_completed_at"))
          raise Failure, "IMAGE_SCAN_TIME_INVALID" if completed_at < started_at
          findings = evidence.fetch("findings")
          finding_keys = %w[critical high unfixed disputed application os runtime base_image]
          raise Failure, "IMAGE_SCAN_FINDINGS_INVALID" unless finding_keys.all? { |key| findings.fetch(key).is_a?(Integer) && findings.fetch(key) >= 0 }
          enforce_threshold!(evidence.fetch("severity_threshold"), findings)
          raise Failure, "IMAGE_SCAN_SUPPRESSIONS_INVALID" unless evidence.fetch("suppressions").is_a?(Array)
          true
        rescue KeyError, ArgumentError
          raise Failure, "IMAGE_SCAN_EVIDENCE_INVALID"
        end

        def enforce_threshold!(threshold, findings)
          raise Failure, "IMAGE_SCAN_THRESHOLD_INVALID" unless SEVERITIES.include?(threshold)
          raise Failure, "IMAGE_SCAN_THRESHOLD_EXCEEDED" if threshold == "CRITICAL" && findings.fetch("critical").positive?
          if threshold == "HIGH" && (findings.fetch("critical").positive? || findings.fetch("high").positive?)
            raise Failure, "IMAGE_SCAN_THRESHOLD_EXCEEDED"
          end
        end
      end
    end
  end
end
