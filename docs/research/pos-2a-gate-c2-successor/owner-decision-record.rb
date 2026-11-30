# frozen_string_literal: true

require "digest"
require "json"
require "time"

module AfterFour
  module GateC2
    module OwnerDecisionRecord
      SHA256 = /\A[0-9a-f]{64}\z/
      IDS = %w[
        C2-OWNER-01-LIFECYCLE C2-OWNER-02-POSTGRES-PROVENANCE C2-OWNER-03-HISTORICAL-RUNNER-CUSTODY
        C2-OWNER-04-HISTORICAL-FINGERPRINT C2-OWNER-05-HISTORICAL-DOCKER C2-OWNER-06-SCAN-POLICY
        C2-OWNER-07-AUTHORIZATION-B
      ].freeze
      AUTHORITY_BOUNDARY = {
        "authorization_b" => "NOT_GRANTED",
        "successor_image" => "NOT_BUILT",
        "authorization_c" => "NOT_READY",
        "gate_c2" => "NOT_EXECUTED_NO_PASS"
      }.freeze
      ALLOWED_OUTCOMES = {
        "C2-OWNER-01-LIFECYCLE" => %w[
          ACCEPT_WITH_RECORDED_LIMITATION REQUIRE_STATEFUL_V2_REMEDIATION DECLINE DEFER_PENDING_EVIDENCE
        ],
        "C2-OWNER-02-POSTGRES-PROVENANCE" => %w[
          ACCEPT_UNVERIFIED_PROVENANCE_EXCEPTION REQUIRE_CRYPTOGRAPHIC_VERIFICATION DECLINE DEFER_PENDING_EVIDENCE
        ],
        "C2-OWNER-03-HISTORICAL-RUNNER-CUSTODY" => %w[
          ACCEPT_HISTORICAL_CUSTODY_EXCEPTION REQUIRE_VERIFIABLE_CUSTODY DECLINE DEFER_PENDING_EVIDENCE
        ],
        "C2-OWNER-04-HISTORICAL-FINGERPRINT" => %w[
          ACCEPT_HISTORICAL_LIMITATION_WITH_FRESH_CONTROLS DECLINE_LINEAGE DEFER_PENDING_EVIDENCE
        ],
        "C2-OWNER-05-HISTORICAL-DOCKER" => %w[
          ACCEPT_HISTORICAL_LIMITATION_WITH_FRESH_CONTROLS REQUIRE_CLEAN_EXECUTION_ENVIRONMENT DECLINE_LINEAGE
          DEFER_PENDING_EVIDENCE
        ],
        "C2-OWNER-06-SCAN-POLICY" => %w[
          APPROVE_RECOMMENDED_SCAN_POLICY_WITH_PINNED_ASSETS_REQUIRED REQUIRE_ALTERNATIVE_SCAN_POLICY DECLINE
          DEFER_PENDING_EVIDENCE
        ],
        "C2-OWNER-07-AUTHORIZATION-B" => %w[
          PROCEED_TO_SEPARATE_AUTHORIZATION_B_ISSUANCE DECLINE_AUTHORIZATION_B DEFER_PENDING_EVIDENCE
        ]
      }.freeze
      ACCEPTANCE_OUTCOMES = {
        "C2-OWNER-01-LIFECYCLE" => "ACCEPT_WITH_RECORDED_LIMITATION",
        "C2-OWNER-02-POSTGRES-PROVENANCE" => "ACCEPT_UNVERIFIED_PROVENANCE_EXCEPTION",
        "C2-OWNER-03-HISTORICAL-RUNNER-CUSTODY" => "ACCEPT_HISTORICAL_CUSTODY_EXCEPTION",
        "C2-OWNER-04-HISTORICAL-FINGERPRINT" => "ACCEPT_HISTORICAL_LIMITATION_WITH_FRESH_CONTROLS",
        "C2-OWNER-05-HISTORICAL-DOCKER" => "ACCEPT_HISTORICAL_LIMITATION_WITH_FRESH_CONTROLS",
        "C2-OWNER-06-SCAN-POLICY" => "APPROVE_RECOMMENDED_SCAN_POLICY_WITH_PINNED_ASSETS_REQUIRED",
        "C2-OWNER-07-AUTHORIZATION-B" => "PROCEED_TO_SEPARATE_AUTHORIZATION_B_ISSUANCE"
      }.freeze
      RECORD_KEYS = %w[schema_version status authority decisions].freeze
      DECISION_KEYS = %w[decision_id exact_scope evidence_identity allowed_outcomes owner_decision].freeze
      OWNER_DECISION_KEYS = %w[outcome decision_text decided_at approval_provenance].freeze
      PROVENANCE_KEYS = %w[authority actor source_type source_reference].freeze

      class Failure < StandardError
        attr_reader :code

        def initialize(code)
          @code = code
          super("Gate C2 Owner decision record rejected")
        end
      end

      module_function

      def prepare(decision_package_bytes:, expected_decision_package_sha256:)
        package_sha256 = Digest::SHA256.hexdigest(decision_package_bytes)
        raise Failure, "OWNER_DECISION_PACKAGE_HASH_MISMATCH" unless package_sha256 == expected_decision_package_sha256

        package = JSON.parse(decision_package_bytes, allow_duplicate_key: false)
        validate_package_boundary!(package)
        decisions = package.fetch("decisions")

        {
          "schema_version" => "after-four-gate-c2-owner-decision-record-v1",
          "status" => "OWNER_DECISIONS_PENDING",
          "authority" => "NOT_AUTHORIZED",
          "decisions" => decisions.map do |decision|
            decision_evidence = decision.reject { |key, _value| key == "owner_decision" }
            {
              "decision_id" => decision.fetch("id"),
              "exact_scope" => decision.fetch("precise_scope_of_acceptance"),
              "evidence_identity" => {
                "decision_package_sha256" => package_sha256,
                "build_request_sha256" => package.fetch("build_request_sha256"),
                "proposed_authorization_b_decision_sha256" => package.fetch("proposed_authorization_b_decision_sha256"),
                "review_wrapper_sha256" => package.fetch("review_wrapper_sha256"),
                "decision_evidence_sha256" => Digest::SHA256.hexdigest(JSON.generate(decision_evidence) + "\n")
              },
              "allowed_outcomes" => decision.fetch("allowed_outcomes"),
              "owner_decision" => nil
            }
          end
        }
      rescue JSON::ParserError, KeyError, TypeError
        raise Failure, "OWNER_DECISION_PACKAGE_INVALID"
      end

      def assess(decision_package_bytes:, expected_decision_package_sha256:, decision_record_bytes:)
        expected = prepare(
          decision_package_bytes: decision_package_bytes,
          expected_decision_package_sha256: expected_decision_package_sha256
        )
        record = JSON.parse(decision_record_bytes, allow_duplicate_key: false)
        valid = record.is_a?(Hash) && record.keys == RECORD_KEYS
        valid &&= record.fetch("schema_version") == expected.fetch("schema_version")
        valid &&= %w[OWNER_DECISIONS_PENDING OWNER_DECISIONS_RECORDED].include?(record.fetch("status"))
        valid &&= record.fetch("authority") == "NOT_AUTHORIZED"
        decisions = record.fetch("decisions")
        valid &&= decisions.is_a?(Array) && decisions.length == IDS.length
        valid &&= decisions.each_with_index.all? do |entry, index|
          expected_entry = expected.fetch("decisions").fetch(index)
          entry.is_a?(Hash) && entry.keys == DECISION_KEYS &&
            entry.reject { |key, _value| key == "owner_decision" } ==
              expected_entry.reject { |key, _value| key == "owner_decision" } &&
            valid_owner_decision?(entry.fetch("owner_decision"), entry.fetch("allowed_outcomes"))
        end
        raise Failure, "OWNER_DECISION_RECORD_INVALID" unless valid

        pending_ids = decisions.filter_map do |entry|
          entry.fetch("decision_id") if entry.fetch("owner_decision").nil?
        end
        expected_status = pending_ids.empty? ? "OWNER_DECISIONS_RECORDED" : "OWNER_DECISIONS_PENDING"
        raise Failure, "OWNER_DECISION_RECORD_INVALID" unless record.fetch("status") == expected_status

        prerequisite_decisions = decisions.first(6)
        authorization_b_decision = decisions.last.fetch("owner_decision")
        if authorization_b_decision && prerequisite_decisions.any? { |entry| entry.fetch("owner_decision").nil? }
          raise Failure, "OWNER_DECISION_DEPENDENCY_INVALID"
        end

        accepted_prerequisites = prerequisite_decisions.all? do |entry|
          entry.dig("owner_decision", "outcome") == ACCEPTANCE_OUTCOMES.fetch(entry.fetch("decision_id"))
        end
        if authorization_b_decision&.fetch("outcome") == ACCEPTANCE_OUTCOMES.fetch(IDS.last) && !accepted_prerequisites
          raise Failure, "OWNER_DECISION_DEPENDENCY_INVALID"
        end

        blocking_ids = decisions.filter_map do |entry|
          outcome = entry.dig("owner_decision", "outcome")
          entry.fetch("decision_id") if outcome && outcome != ACCEPTANCE_OUTCOMES.fetch(entry.fetch("decision_id"))
        end
        authorization_b_reviewable = authorization_b_decision.nil? ||
          authorization_b_decision.fetch("outcome") == ACCEPTANCE_OUTCOMES.fetch(IDS.last)

        {
          "technical_status" => "TECHNICAL_PACKAGE_VALIDATED",
          "owner_decision_status" => expected_status,
          "authorization_b_readiness" => accepted_prerequisites && authorization_b_reviewable ?
            "READY_FOR_OWNER_AUTHORIZATION_B_REVIEW" : "OWNER_DECISIONS_PENDING",
          "authority" => "NOT_AUTHORIZED",
          "pending_decision_ids" => pending_ids,
          "blocking_decision_ids" => blocking_ids,
          "separate_authorization_b_still_required" => true
        }
      rescue JSON::ParserError, KeyError, TypeError
        raise Failure, "OWNER_DECISION_RECORD_INVALID"
      end

      def validate_package_boundary!(package)
        valid = package.is_a?(Hash)
        valid &&= package.fetch("schema_version") == "after-four-gate-c2-owner-coordinator-decision-package-v2"
        valid &&= package.fetch("status") == "PENDING_OWNER_COORDINATOR_DECISIONS"
        valid &&= package.fetch("authority") == "NOT_AUTHORIZED"
        valid &&= package.fetch("authority_boundary") == AUTHORITY_BOUNDARY
        valid &&= %w[build_request_sha256 proposed_authorization_b_decision_sha256 review_wrapper_sha256].all? do |key|
          package.fetch(key).is_a?(String) && package.fetch(key).match?(SHA256)
        end
        decisions = package.fetch("decisions")
        valid &&= decisions.is_a?(Array) && decisions.map { |entry| entry.fetch("id") } == IDS
        valid &&= decisions.all? do |decision|
          id = decision.fetch("id")
          decision.fetch("owner_decision").nil? &&
            decision.fetch("precise_scope_of_acceptance").is_a?(String) &&
            !decision.fetch("precise_scope_of_acceptance").empty? &&
            decision.fetch("allowed_outcomes") == ALLOWED_OUTCOMES.fetch(id)
        end
        raise Failure, "OWNER_DECISION_PACKAGE_INVALID" unless valid
      end
      private_class_method :validate_package_boundary!

      def valid_owner_decision?(decision, allowed_outcomes)
        return true if decision.nil?
        return false unless decision.is_a?(Hash) && decision.keys == OWNER_DECISION_KEYS
        return false unless allowed_outcomes.include?(decision.fetch("outcome"))
        return false unless nonempty_string?(decision.fetch("decision_text"))
        return false unless rfc3339_with_zone?(decision.fetch("decided_at"))

        provenance = decision.fetch("approval_provenance")
        provenance.is_a?(Hash) && provenance.keys == PROVENANCE_KEYS &&
          %w[OWNER OWNER_COORDINATOR].include?(provenance.fetch("authority")) &&
          nonempty_string?(provenance.fetch("actor")) &&
          provenance.fetch("source_type") == "OWNER_PROVIDED_RECORD" &&
          nonempty_string?(provenance.fetch("source_reference"))
      rescue KeyError, TypeError
        false
      end
      private_class_method :valid_owner_decision?

      def nonempty_string?(value)
        value.is_a?(String) && !value.strip.empty?
      end
      private_class_method :nonempty_string?

      def rfc3339_with_zone?(value)
        return false unless value.is_a?(String)
        return false unless value.match?(/\A\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(?:\.\d+)?(?:Z|[+-]\d{2}:\d{2})\z/)

        Time.iso8601(value)
        true
      rescue ArgumentError
        false
      end
      private_class_method :rfc3339_with_zone?
    end
  end
end
