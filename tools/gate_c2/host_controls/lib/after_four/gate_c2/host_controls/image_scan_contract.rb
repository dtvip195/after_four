# frozen_string_literal: true

module AfterFour
  module GateC2
    module HostControls
      module ImageScanContract
        SHA256 = /\A[0-9a-f]{64}\z/
        IMAGE_DIGEST = /\A[a-z0-9][a-z0-9._\/-]*@sha256:[0-9a-f]{64}\z/
        SEVERITIES = %w[HIGH CRITICAL].freeze
        SUPPORTED_GRYPE_REPORT_VERSIONS = ["0.121.3"].freeze
        module_function

        def pending(platform:, severity_threshold:)
          raise Failure, "IMAGE_SCAN_THRESHOLD_INVALID" unless SEVERITIES.include?(severity_threshold)
          {
            "schema_version" => "after-four-gate-c2-image-scan-evidence-v4",
            "status" => "PENDING_SUCCESSOR_IMAGE",
            "platform" => platform,
            "severity_threshold" => severity_threshold,
            "image_digest" => nil,
            "platform_manifest_digest" => nil,
            "scanner" => nil,
            "sbom_generator" => nil,
            "vulnerability_database" => nil,
            "scan_configuration_sha256" => nil,
            "raw_report_sha256" => nil,
            "syft_sbom_sha256" => nil,
            "spdx_sbom_sha256" => nil,
            "scan_started_at" => nil,
            "scan_completed_at" => nil,
            "findings" => nil,
            "ignored_matches_state" => nil,
            "suppressions" => []
          }
        end

        def validate_complete!(
          evidence, expected_image_digest:, expected_platform:, expected_platform_manifest_digest:,
          expected_severity_threshold:,
          maximum_database_age_seconds:, verification_time:, expected_scanner:,
          expected_sbom_generator:, expected_database_identity:, scan_configuration_bytes:,
          database_status_bytes:, raw_report_bytes:, syft_sbom_bytes:, spdx_sbom_bytes:
        )
          expected_keys = %w[
            schema_version status platform severity_threshold image_digest platform_manifest_digest
            scanner sbom_generator vulnerability_database scan_configuration_sha256 raw_report_sha256
            syft_sbom_sha256 spdx_sbom_sha256 scan_started_at scan_completed_at findings
            ignored_matches_state suppressions
          ]
          raise Failure, "IMAGE_SCAN_SCHEMA_INVALID" unless evidence.is_a?(Hash) && evidence.keys == expected_keys
          raise Failure, "IMAGE_SCAN_SCHEMA_INVALID" unless evidence.fetch("schema_version") == "after-four-gate-c2-image-scan-evidence-v4"
          raise Failure, "IMAGE_SCAN_STATUS_INVALID" unless evidence.fetch("status") == "COMPLETE"
          platform = evidence.fetch("platform")
          raise Failure, "IMAGE_SCAN_PLATFORM_INVALID" unless platform.is_a?(String) && platform.match?(/\Alinux\/[a-z0-9_]+\z/)
          raise Failure, "IMAGE_SCAN_PLATFORM_MISMATCH" if expected_platform && platform != expected_platform
          raise Failure, "IMAGE_SCAN_THRESHOLD_MISMATCH" unless evidence.fetch("severity_threshold") == expected_severity_threshold
          digest = evidence.fetch("image_digest")
          raise Failure, "IMAGE_SCAN_DIGEST_INVALID" unless digest.is_a?(String) && digest.match?(IMAGE_DIGEST)
          raise Failure, "IMAGE_SCAN_DIGEST_MISMATCH" if expected_image_digest && digest != expected_image_digest
          manifest_digest = evidence.fetch("platform_manifest_digest")
          raise Failure, "IMAGE_SCAN_PLATFORM_DIGEST_INVALID" unless manifest_digest.is_a?(String) && manifest_digest.match?(/\Asha256:[0-9a-f]{64}\z/)
          raise Failure, "IMAGE_SCAN_PLATFORM_DIGEST_MISMATCH" unless manifest_digest == expected_platform_manifest_digest
          scanner = evidence.fetch("scanner")
          sbom_generator = evidence.fetch("sbom_generator")
          database = evidence.fetch("vulnerability_database")
          [scanner, sbom_generator].each do |tool|
            valid_identity = tool.is_a?(Hash) && tool.keys == %w[name version binary_sha256]
            valid_identity &&= tool.values_at("name", "version").all? { |value| value.is_a?(String) && !value.empty? }
            valid_identity &&= tool.fetch("binary_sha256").is_a?(String) && tool.fetch("binary_sha256").match?(SHA256)
            raise Failure, "IMAGE_SCAN_TOOL_INVALID" unless valid_identity
          end
          raise Failure, "IMAGE_SCAN_SCANNER_MISMATCH" unless scanner == expected_scanner
          raise Failure, "IMAGE_SCAN_SBOM_GENERATOR_MISMATCH" unless sbom_generator == expected_sbom_generator
          database_keys = %w[identity status_sha256 schema_version provider_names built_at]
          raise Failure, "IMAGE_SCAN_DATABASE_INVALID" unless database.is_a?(Hash) && database.keys == database_keys
          identity = database.fetch("identity")
          status_sha256 = database.fetch("status_sha256")
          provider_names = database.fetch("provider_names")
          raise Failure, "IMAGE_SCAN_DATABASE_INVALID" unless identity.is_a?(String) && identity.match?(/\Asha256:[0-9a-f]{64}\z/)
          raise Failure, "IMAGE_SCAN_DATABASE_MISMATCH" unless identity == expected_database_identity
          raise Failure, "IMAGE_SCAN_DATABASE_INVALID" unless status_sha256.is_a?(String) && status_sha256.match?(SHA256)
          valid_provider_names = provider_names.is_a?(Array) && !provider_names.empty?
          valid_provider_names &&= provider_names == provider_names.sort && provider_names.uniq == provider_names
          valid_provider_names &&= provider_names.all? { |name| name.is_a?(String) && !name.empty? }
          raise Failure, "IMAGE_SCAN_DATABASE_INVALID" unless valid_provider_names
          raise Failure, "IMAGE_SCAN_DATABASE_STATUS_MISMATCH" unless Digest::SHA256.hexdigest(database_status_bytes) == database.fetch("status_sha256")
          database_status = validate_database_status!(database_status_bytes, database)
          database_time = Time.iso8601(database.fetch("built_at"))
          verified_at = Time.iso8601(verification_time)
          age = verified_at - database_time
          fresh = maximum_database_age_seconds.is_a?(Integer) && maximum_database_age_seconds.positive?
          fresh &&= age.between?(0, maximum_database_age_seconds)
          raise Failure, "IMAGE_SCAN_DATABASE_STALE" unless fresh
          %w[scan_configuration_sha256 raw_report_sha256 syft_sbom_sha256 spdx_sbom_sha256].each do |key|
            raise Failure, "IMAGE_SCAN_EVIDENCE_HASH_INVALID" unless evidence.fetch(key).match?(SHA256)
          end
          raise Failure, "IMAGE_SCAN_CONFIGURATION_MISMATCH" unless Digest::SHA256.hexdigest(scan_configuration_bytes) == evidence.fetch("scan_configuration_sha256")
          raise Failure, "IMAGE_SCAN_RAW_REPORT_MISMATCH" unless Digest::SHA256.hexdigest(raw_report_bytes) == evidence.fetch("raw_report_sha256")
          raise Failure, "IMAGE_SCAN_SYFT_SBOM_MISMATCH" unless Digest::SHA256.hexdigest(syft_sbom_bytes) == evidence.fetch("syft_sbom_sha256")
          raise Failure, "IMAGE_SCAN_SPDX_SBOM_MISMATCH" unless Digest::SHA256.hexdigest(spdx_sbom_bytes) == evidence.fetch("spdx_sbom_sha256")
          configuration = validate_configuration!(scan_configuration_bytes, evidence)
          started_at = Time.iso8601(evidence.fetch("scan_started_at"))
          completed_at = Time.iso8601(evidence.fetch("scan_completed_at"))
          valid_chronology = database_time <= started_at && started_at <= completed_at && completed_at <= verified_at
          raise Failure, "IMAGE_SCAN_TIME_INVALID" unless valid_chronology
          findings = evidence.fetch("findings")
          raise Failure, "IMAGE_SCAN_FINDINGS_INVALID" unless valid_findings_shape?(findings)
          validate_report_semantics!(
            raw_report_bytes, syft_sbom_bytes, spdx_sbom_bytes, findings, evidence,
            configuration, database_status
          )
          enforce_threshold!(evidence.fetch("severity_threshold"), findings)
          suppressions = evidence.fetch("suppressions")
          raise Failure, "IMAGE_SCAN_SUPPRESSIONS_UNSUPPORTED" unless suppressions == []
          true
        rescue JSON::ParserError, KeyError, ArgumentError
          raise Failure, "IMAGE_SCAN_EVIDENCE_INVALID"
        end

        def enforce_threshold!(threshold, findings)
          raise Failure, "IMAGE_SCAN_THRESHOLD_INVALID" unless SEVERITIES.include?(threshold)
          severity = findings.fetch("severity")
          raise Failure, "IMAGE_SCAN_THRESHOLD_EXCEEDED" if threshold == "CRITICAL" && severity.fetch("critical").positive?
          if threshold == "HIGH" && (severity.fetch("critical").positive? || severity.fetch("high").positive?)
            raise Failure, "IMAGE_SCAN_THRESHOLD_EXCEEDED"
          end
        end

        def validate_report_semantics!(raw_report_bytes, syft_sbom_bytes, spdx_sbom_bytes, findings, evidence, configuration, database_status)
          report = JSON.parse(raw_report_bytes, allow_duplicate_key: false)
          descriptor = report.fetch("descriptor")
          raise Failure, "IMAGE_SCAN_REPORT_INVALID" unless descriptor.fetch("name") == "grype"
          report_version = descriptor.fetch("version")
          raise Failure, "IMAGE_SCAN_REPORT_VERSION_UNSUPPORTED" unless SUPPORTED_GRYPE_REPORT_VERSIONS.include?(report_version)
          raise Failure, "IMAGE_SCAN_REPORT_INVALID" unless report_version == evidence.dig("scanner", "version")

          syft = JSON.parse(syft_sbom_bytes, allow_duplicate_key: false)
          raise Failure, "IMAGE_SCAN_SYFT_SBOM_INVALID" unless syft.fetch("artifacts").is_a?(Array) && syft.fetch("source").is_a?(Hash)
          validate_syft_source!(syft.fetch("source"), evidence)
          validate_report_source!(report.fetch("source"), syft.fetch("source"), configuration, report_version)
          validate_suppression_configuration!(descriptor.fetch("configuration"), report, evidence, report_version)
          database_descriptor = descriptor.fetch("db")
          raise Failure, "IMAGE_SCAN_DATABASE_STATUS_MISMATCH" unless database_descriptor.fetch("status") == database_status
          providers = database_descriptor.fetch("providers")
          provider_names = providers.is_a?(Hash) ? providers.keys.sort : []
          raise Failure, "IMAGE_SCAN_DATABASE_PROVIDER_MISMATCH" unless provider_names == evidence.dig("vulnerability_database", "provider_names")
          providers.each_value do |provider|
            valid_provider = provider.is_a?(Hash) && provider.keys == %w[captured input]
            valid_provider &&= provider.fetch("captured").is_a?(String) && !provider.fetch("captured").empty?
            valid_provider &&= provider.fetch("input").is_a?(String) && !provider.fetch("input").empty?
            begin
              Time.iso8601(provider.fetch("captured")) if valid_provider
            rescue ArgumentError
              valid_provider = false
            end
            raise Failure, "IMAGE_SCAN_DATABASE_PROVIDER_INVALID" unless valid_provider
          end
          matches = report.fetch("matches")
          raise Failure, "IMAGE_SCAN_REPORT_INVALID" unless matches.is_a?(Array)

          syft_ids = syft.fetch("artifacts").map { |artifact| artifact.fetch("id") }
          raise Failure, "IMAGE_SCAN_SYFT_SBOM_INVALID" unless syft_ids.uniq.length == syft_ids.length

          derived = empty_findings
          matches.each do |match|
            severity = match.fetch("vulnerability").fetch("severity").to_s.downcase
            raise Failure, "IMAGE_SCAN_REPORT_INVALID" unless derived.fetch("severity").key?(severity)
            fix_state = match.dig("vulnerability", "fix", "state").to_s.downcase
            raise Failure, "IMAGE_SCAN_REPORT_INVALID" unless derived.fetch("fix_state").key?(fix_state)
            artifact = match.fetch("artifact")
            raise Failure, "IMAGE_SCAN_REPORT_SBOM_MISMATCH" unless syft_ids.include?(artifact.fetch("id"))
            artifact_type = artifact.fetch("type")
            raise Failure, "IMAGE_SCAN_REPORT_INVALID" unless artifact_type.is_a?(String) && !artifact_type.empty?
            language = artifact["language"]
            raise Failure, "IMAGE_SCAN_REPORT_INVALID" unless language.nil? || language.is_a?(String)
            language = "none" if language.nil? || language.empty?
            derived.fetch("severity")[severity] += 1
            derived.fetch("fix_state")[fix_state] += 1
            derived.fetch("artifact_type")[artifact_type] = derived.fetch("artifact_type").fetch(artifact_type, 0) + 1
            derived.fetch("artifact_language")[language] = derived.fetch("artifact_language").fetch(language, 0) + 1
          end
          raise Failure, "IMAGE_SCAN_FINDINGS_MISMATCH" unless findings == derived

          sbom = JSON.parse(spdx_sbom_bytes, allow_duplicate_key: false)
          valid_spdx = sbom.fetch("spdxVersion") == "SPDX-2.3" && sbom.fetch("packages").is_a?(Array)
          raise Failure, "IMAGE_SCAN_SBOM_INVALID" unless valid_spdx
        end

        def validate_configuration!(bytes, evidence)
          value = JSON.parse(bytes, allow_duplicate_key: false)
          keys = %w[
            schema_version image_digest platform platform_manifest_digest scanner sbom_generator vulnerability_database_identity
            database_status_sha256 syft_sbom_path raw_report_sha256 syft_sbom_sha256 spdx_sbom_sha256
          ]
          raise Failure, "IMAGE_SCAN_CONFIGURATION_INVALID" unless value.keys == keys
          raise Failure, "IMAGE_SCAN_CONFIGURATION_INVALID" unless bytes == JSON.generate(value) + "\n"
          expected = {
            "schema_version" => "after-four-gate-c2-scan-configuration-v4",
            "image_digest" => evidence.fetch("image_digest"), "platform" => evidence.fetch("platform"),
            "platform_manifest_digest" => evidence.fetch("platform_manifest_digest"),
            "scanner" => evidence.fetch("scanner"), "sbom_generator" => evidence.fetch("sbom_generator"),
            "vulnerability_database_identity" => evidence.dig("vulnerability_database", "identity"),
            "database_status_sha256" => evidence.dig("vulnerability_database", "status_sha256"),
            "syft_sbom_path" => value.fetch("syft_sbom_path"),
            "raw_report_sha256" => evidence.fetch("raw_report_sha256"),
            "syft_sbom_sha256" => evidence.fetch("syft_sbom_sha256"),
            "spdx_sbom_sha256" => evidence.fetch("spdx_sbom_sha256")
          }
          raise Failure, "IMAGE_SCAN_CONFIGURATION_MISMATCH" unless value == expected
          value
        end

        def validate_syft_source!(source, evidence)
          raise Failure, "IMAGE_SCAN_SYFT_SOURCE_MISMATCH" unless source.fetch("type") == "image"
          metadata = source.fetch("metadata")
          raise Failure, "IMAGE_SCAN_SYFT_SOURCE_MISMATCH" unless metadata.is_a?(Hash)
          repository_digests = metadata.fetch("repoDigests")
          expected_os, expected_architecture = evidence.fetch("platform").split("/", 2)
          matches_candidate = repository_digests.is_a?(Array)
          matches_candidate &&= repository_digests.include?(evidence.fetch("image_digest"))
          matches_candidate &&= metadata.fetch("manifestDigest") == evidence.fetch("platform_manifest_digest")
          matches_candidate &&= metadata.fetch("os") == expected_os
          matches_candidate &&= metadata.fetch("architecture") == expected_architecture
          raise Failure, "IMAGE_SCAN_SYFT_SOURCE_MISMATCH" unless matches_candidate
        end

        def validate_report_source!(source, syft_source, configuration, report_version)
          raise Failure, "IMAGE_SCAN_REPORT_INVALID" unless source.is_a?(Hash) && source.keys == %w[type target]
          case source.fetch("type")
          when "sbom-file"
            target = source.fetch("target")
            raise Failure, "IMAGE_SCAN_REPORT_INVALID" unless target.is_a?(String)
            raise Failure, "IMAGE_SCAN_REPORT_SOURCE_MISMATCH" unless target == configuration.fetch("syft_sbom_path")
          when "image"
            raise Failure, "IMAGE_SCAN_REPORT_VERSION_UNSUPPORTED" unless report_version == "0.121.3"
            target = source.fetch("target")
            raise Failure, "IMAGE_SCAN_REPORT_INVALID" unless target.is_a?(Hash)
            raise Failure, "IMAGE_SCAN_REPORT_SOURCE_MISMATCH" unless target == syft_source.fetch("metadata")
          else
            raise Failure, "IMAGE_SCAN_REPORT_INVALID"
          end
        end

        def validate_database_status!(bytes, database)
          value = JSON.parse(bytes, allow_duplicate_key: false)
          allowed_keys = %w[schemaVersion from built path valid error]
          required_keys = %w[schemaVersion built path valid]
          raise Failure, "IMAGE_SCAN_DATABASE_STATUS_INVALID" unless value.is_a?(Hash)
          raise Failure, "IMAGE_SCAN_DATABASE_STATUS_INVALID" unless (value.keys - allowed_keys).empty?
          raise Failure, "IMAGE_SCAN_DATABASE_STATUS_INVALID" unless (required_keys - value.keys).empty?
          raise Failure, "IMAGE_SCAN_DATABASE_STATUS_INVALID" unless value.fetch("valid") == true && value.fetch("error", nil).nil?
          raise Failure, "IMAGE_SCAN_DATABASE_STATUS_MISMATCH" unless value.fetch("schemaVersion") == database.fetch("schema_version")
          raise Failure, "IMAGE_SCAN_DATABASE_STATUS_MISMATCH" unless value.fetch("built") == database.fetch("built_at")
          value
        end

        def validate_suppression_configuration!(configuration, report, evidence, report_version)
          expected = {
            "include-matcher-suppressions" => true,
            "only-fixed" => false,
            "only-notfixed" => false,
            "ignore-wontfix" => "",
            "vex-documents" => [],
            "vex-add" => []
          }
          raise Failure, "IMAGE_SCAN_SUPPRESSIONS_UNSUPPORTED" unless configuration.is_a?(Hash)
          raise Failure, "IMAGE_SCAN_SUPPRESSIONS_UNSUPPORTED" unless expected.all? { |key, value| configuration.fetch(key, nil) == value }
          raise Failure, "IMAGE_SCAN_SUPPRESSIONS_UNSUPPORTED" unless configuration.key?("ignore")
          ignore = configuration.fetch("ignore")
          valid_ignore = ignore == [] || (report_version == "0.121.3" && ignore.nil?)
          raise Failure, "IMAGE_SCAN_SUPPRESSIONS_UNSUPPORTED" unless valid_ignore
          state = evidence.fetch("ignored_matches_state")
          if report.key?("ignoredMatches")
            ignored_matches = report.fetch("ignoredMatches")
            raise Failure, "IMAGE_SCAN_IGNORED_MATCHES_INVALID" unless ignored_matches.is_a?(Array)
            if ignored_matches.empty?
              raise Failure, "IMAGE_SCAN_IGNORED_MATCHES_INVALID" unless state == "PRESENT_EMPTY"
            else
              raise Failure, "IMAGE_SCAN_IGNORED_MATCHES_INVALID" unless state == "PRESENT_NONEMPTY"
              raise Failure, "IMAGE_SCAN_SUPPRESSIONS_UNSUPPORTED"
            end
          else
            expected_state = "OMITTED_EMPTY_BY_GRYPE_0_121_3_OMITEMPTY"
            raise Failure, "IMAGE_SCAN_IGNORED_MATCHES_INVALID" unless state == expected_state
          end
        end

        def valid_findings_shape?(findings)
          return false unless findings.is_a?(Hash) && findings.keys == %w[severity fix_state artifact_type artifact_language]
          return false unless findings.values.all? { |values| values.is_a?(Hash) }
          return false unless findings.fetch("severity").keys == empty_findings.fetch("severity").keys
          return false unless findings.fetch("fix_state").keys == empty_findings.fetch("fix_state").keys
          findings.values.all? do |values|
            values.is_a?(Hash) && values.all? do |key, count|
              key.is_a?(String) && !key.empty? && count.is_a?(Integer) && count >= 0
            end
          end
        end

        def empty_findings
          {
            "severity" => %w[unknown negligible low medium high critical].to_h { |key| [key, 0] },
            "fix_state" => %w[unknown fixed not-fixed wont-fix].to_h { |key| [key, 0] },
            "artifact_type" => {},
            "artifact_language" => {}
          }
        end
      end
    end
  end
end
