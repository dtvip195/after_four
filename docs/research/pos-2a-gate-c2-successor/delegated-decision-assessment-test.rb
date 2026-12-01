# frozen_string_literal: true

require "json"
require "minitest/autorun"
require_relative "delegated-decision-assessment"

class DelegatedDecisionAssessmentTest < Minitest::Test
  ROOT = File.expand_path(__dir__)
  PACKAGE_SHA256 = "2604f3d315d9ad4b7a007eb6e5b0b0d38e77a2d3befcdf9602aebc4a4ea6298e"
  MANDATE_SHA256 = "a4d07eed953b39254cb2638c20b413435183efb589946253f04b67af916039c9"

  def bytes(name)
    File.binread(File.join(ROOT, name))
  end

  def assessment
    JSON.parse(bytes("delegated-decision-assessment.json"))
  end

  def validate(assessment_bytes: bytes("delegated-decision-assessment.json"), template_bytes: bytes("owner-decision-record-template.json"))
    AfterFour::GateC2::DelegatedDecisionAssessment.validate!(
      package_bytes: bytes("owner-coordinator-decision-package.json"),
      expected_package_sha256: PACKAGE_SHA256,
      null_template_bytes: template_bytes,
      preparation_manifest_bytes: bytes("preparation-manifest-build-3-historical.json"),
      assessment_bytes: assessment_bytes,
      expected_mandate_sha256: MANDATE_SHA256
    )
  end

  def canonical_bytes(value)
    JSON.pretty_generate(value) + "\n"
  end

  def test_validates_seven_ordered_delegated_outcomes_without_authority
    result = validate

    assert_equal "DELEGATED_ASSESSMENT_VALIDATED", result.fetch("status")
    assert_equal 7, result.fetch("delegated_outcomes_recorded")
    assert_equal "OWNER_DECISIONS_PENDING", result.fetch("canonical_owner_decision_status")
    assert_equal 7, result.fetch("canonical_owner_decisions_null")
    assert_equal false, result.fetch("canonical_provenance_supported")
    assert_equal "NOT_AUTHORIZED", result.fetch("authority")
    assert_equal true, result.fetch("separate_authorization_b_still_required")
    assert_equal "NOT_BUILT", result.fetch("successor_image")
    assert_equal "NOT_READY", result.fetch("authorization_c")
    assert_equal "NOT_EXECUTED_NO_PASS", result.fetch("gate_c2")
  end

  def test_rejects_owner_impersonation_or_generic_approval
    impersonated = assessment
    impersonated.fetch("delegation_provenance")["decision_maker"] = "Owner"
    generic = assessment.merge("overall_approval" => "APPROVED")

    error = assert_raises(AfterFour::GateC2::DelegatedDecisionAssessment::Failure) do
      validate(assessment_bytes: canonical_bytes(impersonated))
    end
    generic_error = assert_raises(AfterFour::GateC2::DelegatedDecisionAssessment::Failure) do
      validate(assessment_bytes: canonical_bytes(generic))
    end

    assert_equal "DELEGATED_PROVENANCE_INVALID", error.code
    assert_equal "DELEGATED_ASSESSMENT_INVALID", generic_error.code
  end

  def test_rejects_proceed_when_a_prerequisite_is_not_the_acceptance_outcome
    invalid = assessment
    invalid.fetch("decisions").first["selected_outcome"] = "REQUIRE_STATEFUL_V2_REMEDIATION"
    invalid.fetch("decisions").last["selected_outcome"] = "PROCEED_TO_SEPARATE_AUTHORIZATION_B_ISSUANCE"

    error = assert_raises(AfterFour::GateC2::DelegatedDecisionAssessment::Failure) do
      validate(assessment_bytes: canonical_bytes(invalid))
    end

    assert_equal "DELEGATED_DECISION_DEPENDENCY_INVALID", error.code
  end

  def test_rejects_a_different_permitted_selection
    changed = assessment
    changed.fetch("decisions").first["selected_outcome"] = "DEFER_PENDING_EVIDENCE"

    error = assert_raises(AfterFour::GateC2::DelegatedDecisionAssessment::Failure) do
      validate(assessment_bytes: canonical_bytes(changed))
    end

    assert_equal "DELEGATED_DECISION_SELECTION_MISMATCH", error.code
  end

  def test_rejects_a_populated_canonical_owner_template
    populated = JSON.parse(bytes("owner-decision-record-template.json"))
    populated.fetch("decisions").first["owner_decision"] = {
      "outcome" => "ACCEPT_WITH_RECORDED_LIMITATION",
      "decision_text" => "Fabricated Owner decision",
      "decided_at" => "2026-12-01T00:00:00+09:00",
      "approval_provenance" => {
        "authority" => "OWNER",
        "actor" => "Fabricated Owner",
        "source_type" => "OWNER_PROVIDED_RECORD",
        "source_reference" => "fabricated"
      }
    }

    error = assert_raises(AfterFour::GateC2::DelegatedDecisionAssessment::Failure) do
      validate(template_bytes: canonical_bytes(populated))
    end

    assert_equal "DELEGATED_TEMPLATE_MISMATCH", error.code
  end
end
