# frozen_string_literal: true

require "digest"
require "json"
require "time"
require_relative "owner-decision-record"

module AfterFour
  module GateC2
    module DelegatedDecisionAssessment
      SHA256 = /\A[0-9a-f]{64}\z/
      BASELINE_COMMIT = "33c2a432f0bce97910c5f06e7113fd8c112ee0bb"
      TOP_LEVEL_KEYS = %w[
        schema_version status authority assessed_at baseline_commit delegation_provenance
        canonical_bindings decisions canonical_owner_record_state authority_boundary
      ].freeze
      DELEGATION_KEYS = %w[
        source_type source_reference source_sha256 delegated_by decision_maker decision_maker_role
        canonical_contract_support
      ].freeze
      BINDING_KEYS = %w[
        owner_package_sha256 null_template_sha256 source_commit source_manifest_sha256
        build_context_sha256 build_request_sha256 proposed_authorization_b_decision_sha256
        review_wrapper_sha256 preparation_manifest_sha256
      ].freeze
      DECISION_KEYS = %w[
        sequence decision_id selected_outcome assessment_text exact_scope evidence_identity
        alternatives_considered residual_limitations dependencies consequence provenance
      ].freeze
      PROVENANCE_KEYS = %w[source_type source_sha256 decision_maker canonical_owner_record_valid].freeze

      EXPECTED_DELEGATION = {
        "source_type" => "OWNER_DELEGATION_MANDATE",
        "source_reference" => "CODEX MASTER MANDATE — POS-2A B2 / GATE C2 — complete all seven Owner decisions",
        "delegated_by" => "OWNER",
        "decision_maker" => "Codex",
        "decision_maker_role" => "DELEGATED_ANALYTICAL_DECISION_MAKER_NOT_HUMAN_OWNER",
        "canonical_contract_support" =>
          "UNSUPPORTED_REQUIRES_OWNER_PROVIDED_RECORD_WITH_OWNER_OR_COORDINATOR_ACTOR"
      }.freeze
      EXPECTED_CANONICAL_STATE = {
        "status" => "OWNER_DECISIONS_PENDING",
        "owner_decisions_null" => 7,
        "canonical_provenance_valid" => false,
        "required_next_step" =>
          "HUMAN_OWNER_OR_COORDINATOR_RATIFICATION_USING_OWNER_PROVIDED_RECORD_OR_ADDITIVE_CONTRACT_CHANGE"
      }.freeze
      EXPECTED_CONSEQUENCE = {
        "authorization_b" => "NOT_ISSUED_BY_THIS_ASSESSMENT",
        "successor_build" => "PROHIBITED_UNTIL_SEPARATE_VALID_AUTHORIZATION_B",
        "authorization_c" => "NOT_READY_NOT_AUTHORIZED",
        "gate_c2_pass" => "NOT_EXECUTED_NO_PASS"
      }.freeze
      SELECTED_OUTCOMES = %w[
        ACCEPT_WITH_RECORDED_LIMITATION
        ACCEPT_UNVERIFIED_PROVENANCE_EXCEPTION
        ACCEPT_HISTORICAL_CUSTODY_EXCEPTION
        ACCEPT_HISTORICAL_LIMITATION_WITH_FRESH_CONTROLS
        ACCEPT_HISTORICAL_LIMITATION_WITH_FRESH_CONTROLS
        REQUIRE_ALTERNATIVE_SCAN_POLICY
        DEFER_PENDING_EVIDENCE
      ].freeze

      class Failure < StandardError
        attr_reader :code

        def initialize(code)
          @code = code
          super("Gate C2 delegated decision assessment rejected")
        end
      end

      module_function

      def validate!(
        package_bytes:, expected_package_sha256:, null_template_bytes:, preparation_manifest_bytes:,
        assessment_bytes:, expected_mandate_sha256:
      )
        reject!("DELEGATED_PACKAGE_HASH_INVALID") unless expected_package_sha256.is_a?(String) &&
          expected_package_sha256.match?(SHA256)
        reject!("DELEGATED_MANDATE_HASH_INVALID") unless expected_mandate_sha256.is_a?(String) &&
          expected_mandate_sha256.match?(SHA256)
        package_sha256 = Digest::SHA256.hexdigest(package_bytes)
        reject!("DELEGATED_PACKAGE_HASH_MISMATCH") unless package_sha256 == expected_package_sha256

        package = parse(package_bytes, "DELEGATED_PACKAGE_INVALID")
        template = parse(null_template_bytes, "DELEGATED_TEMPLATE_INVALID")
        preparation = parse(preparation_manifest_bytes, "DELEGATED_PREPARATION_INVALID")
        assessment = parse(assessment_bytes, "DELEGATED_ASSESSMENT_INVALID")

        expected_template = OwnerDecisionRecord.prepare(
          decision_package_bytes: package_bytes,
          expected_decision_package_sha256: expected_package_sha256
        )
        reject!("DELEGATED_TEMPLATE_MISMATCH") unless template == expected_template
        reject!("DELEGATED_TEMPLATE_NOT_NULL") unless template.fetch("decisions").all? do |entry|
          entry.fetch("owner_decision").nil?
        end

        validate_assessment_shape!(assessment, assessment_bytes)
        validate_delegation!(assessment.fetch("delegation_provenance"), expected_mandate_sha256)
        validate_bindings!(
          assessment.fetch("canonical_bindings"), package, package_sha256,
          Digest::SHA256.hexdigest(null_template_bytes), Digest::SHA256.hexdigest(preparation_manifest_bytes)
        )
        validate_decisions!(assessment.fetch("decisions"), template, expected_mandate_sha256)
        reject!("DELEGATED_CANONICAL_STATE_INVALID") unless
          assessment.fetch("canonical_owner_record_state") == EXPECTED_CANONICAL_STATE
        reject!("DELEGATED_AUTHORITY_BOUNDARY_INVALID") unless
          assessment.fetch("authority_boundary") == OwnerDecisionRecord::AUTHORITY_BOUNDARY
        reject!("DELEGATED_PREPARATION_STATE_INVALID") unless
          preparation.fetch("status") == "PREPARED_NOT_BUILT_NOT_EXECUTED_NO_PASS" &&
            preparation.fetch("successor_outputs").values.all?(&:nil?)

        {
          "status" => "DELEGATED_ASSESSMENT_VALIDATED",
          "delegated_outcomes_recorded" => assessment.fetch("decisions").length,
          "canonical_owner_decision_status" => "OWNER_DECISIONS_PENDING",
          "canonical_owner_decisions_null" => 7,
          "canonical_provenance_supported" => false,
          "decision_07_selected_outcome" => assessment.fetch("decisions").last.fetch("selected_outcome"),
          "authority" => "NOT_AUTHORIZED",
          "separate_authorization_b_still_required" => true,
          "successor_image" => "NOT_BUILT",
          "authorization_c" => "NOT_READY",
          "gate_c2" => "NOT_EXECUTED_NO_PASS"
        }
      rescue KeyError, TypeError, OwnerDecisionRecord::Failure
        reject!("DELEGATED_ASSESSMENT_INVALID")
      end

      def validate_assessment_shape!(assessment, bytes)
        valid = assessment.is_a?(Hash) && assessment.keys == TOP_LEVEL_KEYS
        valid &&= assessment.fetch("schema_version") == "after-four-gate-c2-delegated-decision-assessment-v1"
        valid &&= assessment.fetch("status") == "DELEGATED_ASSESSMENTS_COMPLETE_CANONICAL_OWNER_DECISIONS_PENDING"
        valid &&= assessment.fetch("authority") == "NOT_AUTHORIZED"
        valid &&= assessment.fetch("baseline_commit") == BASELINE_COMMIT
        valid &&= rfc3339_with_zone?(assessment.fetch("assessed_at"))
        valid &&= bytes.b == (JSON.pretty_generate(assessment) + "\n").b
        reject!("DELEGATED_ASSESSMENT_INVALID") unless valid
      end
      private_class_method :validate_assessment_shape!

      def validate_delegation!(provenance, expected_mandate_sha256)
        valid = provenance.is_a?(Hash) && provenance.keys == DELEGATION_KEYS
        valid &&= EXPECTED_DELEGATION.all? { |key, value| provenance.fetch(key) == value }
        valid &&= provenance.fetch("source_sha256") == expected_mandate_sha256
        reject!("DELEGATED_PROVENANCE_INVALID") unless valid
      end
      private_class_method :validate_delegation!

      def validate_bindings!(bindings, package, package_sha256, template_sha256, preparation_sha256)
        expected = {
          "owner_package_sha256" => package_sha256,
          "null_template_sha256" => template_sha256,
          "source_commit" => package.fetch("build_source_commit"),
          "source_manifest_sha256" => package.fetch("source_manifest_sha256"),
          "build_context_sha256" => package.fetch("build_context_sha256"),
          "build_request_sha256" => package.fetch("build_request_sha256"),
          "proposed_authorization_b_decision_sha256" =>
            package.fetch("proposed_authorization_b_decision_sha256"),
          "review_wrapper_sha256" => package.fetch("review_wrapper_sha256"),
          "preparation_manifest_sha256" => preparation_sha256
        }
        reject!("DELEGATED_BINDING_INVALID") unless bindings.is_a?(Hash) && bindings.keys == BINDING_KEYS
        reject!("DELEGATED_BINDING_INVALID") unless bindings == expected
      end
      private_class_method :validate_bindings!

      def validate_decisions!(decisions, template, expected_mandate_sha256)
        reject!("DELEGATED_DECISION_ORDER_INVALID") unless decisions.is_a?(Array) &&
          decisions.map { |entry| entry.fetch("decision_id") } == OwnerDecisionRecord::IDS

        decisions.each_with_index do |entry, index|
          expected = template.fetch("decisions").fetch(index)
          valid = entry.is_a?(Hash) && entry.keys == DECISION_KEYS
          valid &&= entry.fetch("sequence") == index + 1
          valid &&= entry.fetch("selected_outcome").then { |outcome| expected.fetch("allowed_outcomes").include?(outcome) }
          valid &&= nonempty_string?(entry.fetch("assessment_text"))
          valid &&= entry.fetch("exact_scope") == expected.fetch("exact_scope")
          valid &&= entry.fetch("evidence_identity") == expected.fetch("evidence_identity")
          valid &&= nonempty_string_array?(entry.fetch("alternatives_considered"))
          valid &&= nonempty_string_array?(entry.fetch("residual_limitations"))
          expected_dependencies = index == 6 ? OwnerDecisionRecord::IDS.first(6) : []
          valid &&= entry.fetch("dependencies") == expected_dependencies
          valid &&= entry.fetch("consequence") == EXPECTED_CONSEQUENCE
          provenance = entry.fetch("provenance")
          valid &&= provenance.is_a?(Hash) && provenance.keys == PROVENANCE_KEYS
          valid &&= provenance == {
            "source_type" => "OWNER_DELEGATION_MANDATE",
            "source_sha256" => expected_mandate_sha256,
            "decision_maker" => "Codex",
            "canonical_owner_record_valid" => false
          }
          reject!("DELEGATED_DECISION_INVALID") unless valid
        end

        accepted = decisions.first(6).all? do |entry|
          entry.fetch("selected_outcome") ==
            OwnerDecisionRecord::ACCEPTANCE_OUTCOMES.fetch(entry.fetch("decision_id"))
        end
        decision_07 = decisions.last.fetch("selected_outcome")
        proceed = OwnerDecisionRecord::ACCEPTANCE_OUTCOMES.fetch(OwnerDecisionRecord::IDS.last)
        reject!("DELEGATED_DECISION_DEPENDENCY_INVALID") if decision_07 == proceed && !accepted
        reject!("DELEGATED_DECISION_SELECTION_MISMATCH") unless
          decisions.map { |entry| entry.fetch("selected_outcome") } == SELECTED_OUTCOMES
      end
      private_class_method :validate_decisions!

      def parse(bytes, code)
        JSON.parse(bytes, allow_duplicate_key: false)
      rescue JSON::ParserError
        reject!(code)
      end
      private_class_method :parse

      def rfc3339_with_zone?(value)
        return false unless value.is_a?(String)
        return false unless value.match?(/\A\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(?:\.\d+)?(?:Z|[+-]\d{2}:\d{2})\z/)

        Time.iso8601(value)
        true
      rescue ArgumentError
        false
      end
      private_class_method :rfc3339_with_zone?

      def nonempty_string?(value)
        value.is_a?(String) && !value.strip.empty?
      end
      private_class_method :nonempty_string?

      def nonempty_string_array?(value)
        value.is_a?(Array) && !value.empty? && value.all? { |entry| nonempty_string?(entry) }
      end
      private_class_method :nonempty_string_array?

      def reject!(code)
        raise Failure, code
      end
      private_class_method :reject!
    end
  end
end
