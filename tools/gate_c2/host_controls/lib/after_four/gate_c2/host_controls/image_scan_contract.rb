# frozen_string_literal: true

module AfterFour
  module GateC2
    module HostControls
      module ImageScanContract
        SHA256 = /\A[0-9a-f]{64}\z/
        IMAGE_DIGEST = /\A[a-z0-9][a-z0-9._\/-]*@sha256:[0-9a-f]{64}\z/
        SEVERITIES = %w[HIGH CRITICAL].freeze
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

        def validate_complete!(
          evidence, expected_image_digest:, expected_platform:, expected_severity_threshold:,
          maximum_database_age_seconds:, verification_time:, expected_scanner:,
          expected_sbom_generator:, expected_database_identity:, scan_configuration_bytes:,
          raw_report_bytes:, sbom_bytes:
        )
          raise Failure, "IMAGE_SCAN_SCHEMA_INVALID" unless evidence.fetch("schema_version") == "after-four-gate-c2-image-scan-evidence-v1"
          raise Failure, "IMAGE_SCAN_STATUS_INVALID" unless evidence.fetch("status") == "COMPLETE"
          platform = evidence.fetch("platform")
          raise Failure, "IMAGE_SCAN_PLATFORM_INVALID" unless platform.match?(/\Alinux\/[a-z0-9_]+\z/)
          raise Failure, "IMAGE_SCAN_PLATFORM_MISMATCH" if expected_platform && platform != expected_platform
          raise Failure, "IMAGE_SCAN_THRESHOLD_MISMATCH" unless evidence.fetch("severity_threshold") == expected_severity_threshold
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
          raise Failure, "IMAGE_SCAN_SCANNER_MISMATCH" unless scanner == expected_scanner
          raise Failure, "IMAGE_SCAN_SBOM_GENERATOR_MISMATCH" unless sbom_generator == expected_sbom_generator
          raise Failure, "IMAGE_SCAN_DATABASE_INVALID" unless database.fetch("identity").match?(/\Asha256:[0-9a-f]{64}\z/)
          raise Failure, "IMAGE_SCAN_DATABASE_MISMATCH" unless database.fetch("identity") == expected_database_identity
          database_time = Time.iso8601(database.fetch("updated_at"))
          verified_at = Time.iso8601(verification_time)
          age = verified_at - database_time
          fresh = maximum_database_age_seconds.is_a?(Integer) && maximum_database_age_seconds.positive?
          fresh &&= age.between?(0, maximum_database_age_seconds)
          raise Failure, "IMAGE_SCAN_DATABASE_STALE" unless fresh
          %w[scan_configuration_sha256 raw_report_sha256 sbom_sha256].each do |key|
            raise Failure, "IMAGE_SCAN_EVIDENCE_HASH_INVALID" unless evidence.fetch(key).match?(SHA256)
          end
          raise Failure, "IMAGE_SCAN_CONFIGURATION_MISMATCH" unless Digest::SHA256.hexdigest(scan_configuration_bytes) == evidence.fetch("scan_configuration_sha256")
          raise Failure, "IMAGE_SCAN_RAW_REPORT_MISMATCH" unless Digest::SHA256.hexdigest(raw_report_bytes) == evidence.fetch("raw_report_sha256")
          raise Failure, "IMAGE_SCAN_SBOM_MISMATCH" unless Digest::SHA256.hexdigest(sbom_bytes) == evidence.fetch("sbom_sha256")
          validate_configuration!(scan_configuration_bytes, evidence)
          started_at = Time.iso8601(evidence.fetch("scan_started_at"))
          completed_at = Time.iso8601(evidence.fetch("scan_completed_at"))
          valid_chronology = database_time <= started_at && started_at <= completed_at && completed_at <= verified_at
          raise Failure, "IMAGE_SCAN_TIME_INVALID" unless valid_chronology
          findings = evidence.fetch("findings")
          finding_keys = %w[critical high unfixed disputed application os runtime base_image]
          raise Failure, "IMAGE_SCAN_FINDINGS_INVALID" unless finding_keys.all? { |key| findings.fetch(key).is_a?(Integer) && findings.fetch(key) >= 0 }
          validate_report_semantics!(raw_report_bytes, sbom_bytes, findings)
          enforce_threshold!(evidence.fetch("severity_threshold"), findings)
          suppressions = evidence.fetch("suppressions")
          raise Failure, "IMAGE_SCAN_SUPPRESSIONS_UNSUPPORTED" unless suppressions == []
          true
        rescue JSON::ParserError, KeyError, ArgumentError
          raise Failure, "IMAGE_SCAN_EVIDENCE_INVALID"
        end

        def enforce_threshold!(threshold, findings)
          raise Failure, "IMAGE_SCAN_THRESHOLD_INVALID" unless SEVERITIES.include?(threshold)
          raise Failure, "IMAGE_SCAN_THRESHOLD_EXCEEDED" if threshold == "CRITICAL" && findings.fetch("critical").positive?
          if threshold == "HIGH" && (findings.fetch("critical").positive? || findings.fetch("high").positive?)
            raise Failure, "IMAGE_SCAN_THRESHOLD_EXCEEDED"
          end
        end

        def validate_report_semantics!(raw_report_bytes, sbom_bytes, findings)
          report = JSON.parse(raw_report_bytes)
          matches = report.fetch("matches")
          raise Failure, "IMAGE_SCAN_REPORT_INVALID" unless matches.is_a?(Array)
          counts = { "critical" => 0, "high" => 0 }
          matches.each do |match|
            severity = match.fetch("vulnerability").fetch("severity").to_s.downcase
            counts[severity] += 1 if counts.key?(severity)
          end
          raise Failure, "IMAGE_SCAN_FINDINGS_MISMATCH" unless counts.all? { |key, count| findings.fetch(key) == count }

          sbom = JSON.parse(sbom_bytes)
          valid_spdx = sbom.fetch("spdxVersion").to_s.start_with?("SPDX-") && sbom.fetch("packages").is_a?(Array)
          raise Failure, "IMAGE_SCAN_SBOM_INVALID" unless valid_spdx
        end

        def validate_configuration!(bytes, evidence)
          value = JSON.parse(bytes)
          keys = %w[
            schema_version image_digest platform scanner sbom_generator vulnerability_database_identity
            raw_report_sha256 sbom_sha256
          ]
          raise Failure, "IMAGE_SCAN_CONFIGURATION_INVALID" unless value.keys == keys
          raise Failure, "IMAGE_SCAN_CONFIGURATION_INVALID" unless bytes == JSON.generate(value) + "\n"
          expected = {
            "schema_version" => "after-four-gate-c2-scan-configuration-v1",
            "image_digest" => evidence.fetch("image_digest"), "platform" => evidence.fetch("platform"),
            "scanner" => evidence.fetch("scanner"), "sbom_generator" => evidence.fetch("sbom_generator"),
            "vulnerability_database_identity" => evidence.dig("vulnerability_database", "identity"),
            "raw_report_sha256" => evidence.fetch("raw_report_sha256"),
            "sbom_sha256" => evidence.fetch("sbom_sha256")
          }
          raise Failure, "IMAGE_SCAN_CONFIGURATION_MISMATCH" unless value == expected
        end
      end
    end
  end
end
