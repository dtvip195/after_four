# frozen_string_literal: true

require "digest"
require "json"
require "minitest/autorun"
require "open3"
require "rbconfig"
require "time"
require "tmpdir"
require_relative "owner-decision-record"

class OwnerDecisionRecordTest < Minitest::Test
  IDS = %w[
    C2-OWNER-01-LIFECYCLE C2-OWNER-02-POSTGRES-PROVENANCE C2-OWNER-03-HISTORICAL-RUNNER-CUSTODY
    C2-OWNER-04-HISTORICAL-FINGERPRINT C2-OWNER-05-HISTORICAL-DOCKER C2-OWNER-06-SCAN-POLICY
    C2-OWNER-07-AUTHORIZATION-B
  ].freeze

  ACCEPTANCE_OUTCOMES = {
    "C2-OWNER-01-LIFECYCLE" => "ACCEPT_WITH_RECORDED_LIMITATION",
    "C2-OWNER-02-POSTGRES-PROVENANCE" => "ACCEPT_UNVERIFIED_PROVENANCE_EXCEPTION",
    "C2-OWNER-03-HISTORICAL-RUNNER-CUSTODY" => "ACCEPT_HISTORICAL_CUSTODY_EXCEPTION",
    "C2-OWNER-04-HISTORICAL-FINGERPRINT" => "ACCEPT_HISTORICAL_LIMITATION_WITH_FRESH_CONTROLS",
    "C2-OWNER-05-HISTORICAL-DOCKER" => "ACCEPT_HISTORICAL_LIMITATION_WITH_FRESH_CONTROLS",
    "C2-OWNER-06-SCAN-POLICY" => "APPROVE_RECOMMENDED_SCAN_POLICY_WITH_PINNED_ASSETS_REQUIRED",
    "C2-OWNER-07-AUTHORIZATION-B" => "PROCEED_TO_SEPARATE_AUTHORIZATION_B_ISSUANCE"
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

  def package
    {
      "schema_version" => "after-four-gate-c2-owner-coordinator-decision-package-v2",
      "status" => "PENDING_OWNER_COORDINATOR_DECISIONS",
      "authority" => "NOT_AUTHORIZED",
      "build_request_sha256" => "a" * 64,
      "proposed_authorization_b_decision_sha256" => "b" * 64,
      "review_wrapper_sha256" => "c" * 64,
      "decisions" => IDS.map do |id|
        {
          "id" => id,
          "precise_scope_of_acceptance" => "Exact scope for #{id}",
          "allowed_outcomes" => ALLOWED_OUTCOMES.fetch(id),
          "owner_decision" => nil
        }
      end,
      "authority_boundary" => {
        "authorization_b" => "NOT_GRANTED",
        "successor_image" => "NOT_BUILT",
        "authorization_c" => "NOT_READY",
        "gate_c2" => "NOT_EXECUTED_NO_PASS"
      }
    }
  end

  def package_bytes
    JSON.pretty_generate(package) + "\n"
  end

  def template
    AfterFour::GateC2::OwnerDecisionRecord.prepare(
      decision_package_bytes: package_bytes,
      expected_decision_package_sha256: Digest::SHA256.hexdigest(package_bytes)
    )
  end

  def owner_decision(outcome)
    {
      "outcome" => outcome,
      "decision_text" => "Owner records this exact bounded outcome.",
      "decided_at" => "2026-11-30T12:00:00+09:00",
      "approval_provenance" => {
        "authority" => "OWNER",
        "actor" => "Owner-provided identity",
        "source_type" => "OWNER_PROVIDED_RECORD",
        "source_reference" => "Owner-provided immutable reference"
      }
    }
  end

  def assess(record)
    AfterFour::GateC2::OwnerDecisionRecord.assess(
      decision_package_bytes: package_bytes,
      expected_decision_package_sha256: Digest::SHA256.hexdigest(package_bytes),
      decision_record_bytes: JSON.pretty_generate(record) + "\n"
    )
  end

  def test_prepares_exact_bound_template_without_owner_decisions
    template = AfterFour::GateC2::OwnerDecisionRecord.prepare(
      decision_package_bytes: package_bytes,
      expected_decision_package_sha256: Digest::SHA256.hexdigest(package_bytes)
    )

    assert_equal "after-four-gate-c2-owner-decision-record-v1", template.fetch("schema_version")
    assert_equal "OWNER_DECISIONS_PENDING", template.fetch("status")
    assert_equal "NOT_AUTHORIZED", template.fetch("authority")
    assert_equal IDS, template.fetch("decisions").map { |entry| entry.fetch("decision_id") }
    assert template.fetch("decisions").all? { |entry| entry.fetch("owner_decision").nil? }
    template.fetch("decisions").each do |entry|
      evidence = entry.fetch("evidence_identity")
      assert_equal Digest::SHA256.hexdigest(package_bytes), evidence.fetch("decision_package_sha256")
      assert_equal "a" * 64, evidence.fetch("build_request_sha256")
      assert_equal "b" * 64, evidence.fetch("proposed_authorization_b_decision_sha256")
      assert_equal "c" * 64, evidence.fetch("review_wrapper_sha256")
      assert_match(/\A[0-9a-f]{64}\z/, evidence.fetch("decision_evidence_sha256"))
    end
  end

  def test_assesses_null_template_as_technically_validated_and_owner_pending
    result = assess(template)

    assert_equal "TECHNICAL_PACKAGE_VALIDATED", result.fetch("technical_status")
    assert_equal "OWNER_DECISIONS_PENDING", result.fetch("owner_decision_status")
    assert_equal "OWNER_DECISIONS_PENDING", result.fetch("authorization_b_readiness")
    assert_equal "NOT_AUTHORIZED", result.fetch("authority")
    assert_equal IDS, result.fetch("pending_decision_ids")
  end

  def test_rejects_generic_overall_approval_and_bound_field_tampering
    generic = template.merge("overall_approval" => "APPROVED")
    tampered = Marshal.load(Marshal.dump(template))
    tampered.fetch("decisions").first["exact_scope"] = "broader scope"

    generic_error = assert_raises(AfterFour::GateC2::OwnerDecisionRecord::Failure) { assess(generic) }
    tampered_error = assert_raises(AfterFour::GateC2::OwnerDecisionRecord::Failure) { assess(tampered) }

    assert_equal "OWNER_DECISION_RECORD_INVALID", generic_error.code
    assert_equal "OWNER_DECISION_RECORD_INVALID", tampered_error.code
  end

  def test_rejects_package_hash_mismatch_and_noncanonical_package_outcomes
    hash_error = assert_raises(AfterFour::GateC2::OwnerDecisionRecord::Failure) do
      AfterFour::GateC2::OwnerDecisionRecord.prepare(
        decision_package_bytes: package_bytes,
        expected_decision_package_sha256: "0" * 64
      )
    end
    altered_package = package
    altered_package.fetch("decisions").first["allowed_outcomes"] = ["APPROVED"]
    altered_bytes = JSON.pretty_generate(altered_package) + "\n"
    outcome_error = assert_raises(AfterFour::GateC2::OwnerDecisionRecord::Failure) do
      AfterFour::GateC2::OwnerDecisionRecord.prepare(
        decision_package_bytes: altered_bytes,
        expected_decision_package_sha256: Digest::SHA256.hexdigest(altered_bytes)
      )
    end

    assert_equal "OWNER_DECISION_PACKAGE_HASH_MISMATCH", hash_error.code
    assert_equal "OWNER_DECISION_PACKAGE_INVALID", outcome_error.code
  end

  def test_accepts_a_strict_partial_owner_decision_and_reports_remaining_ids
    record = template
    record.fetch("decisions").first["owner_decision"] = owner_decision(ACCEPTANCE_OUTCOMES.fetch(IDS.first))

    result = assess(record)

    assert_equal "OWNER_DECISIONS_PENDING", result.fetch("owner_decision_status")
    assert_equal IDS.drop(1), result.fetch("pending_decision_ids")
    assert_equal [], result.fetch("blocking_decision_ids")
  end

  def test_rejects_unknown_outcome_and_malformed_provenance
    unknown = template
    unknown.fetch("decisions").first["owner_decision"] = owner_decision("APPROVED")
    malformed = template
    malformed_decision = owner_decision(ACCEPTANCE_OUTCOMES.fetch(IDS.first))
    malformed_decision.fetch("approval_provenance")["source_type"] = "CHAT_INFERENCE"
    malformed.fetch("decisions").first["owner_decision"] = malformed_decision

    unknown_error = assert_raises(AfterFour::GateC2::OwnerDecisionRecord::Failure) { assess(unknown) }
    malformed_error = assert_raises(AfterFour::GateC2::OwnerDecisionRecord::Failure) { assess(malformed) }

    assert_equal "OWNER_DECISION_RECORD_INVALID", unknown_error.code
    assert_equal "OWNER_DECISION_RECORD_INVALID", malformed_error.code
  end

  def test_rejects_authorization_b_decision_before_dependencies
    record = template
    record.fetch("decisions").last["owner_decision"] = owner_decision(ACCEPTANCE_OUTCOMES.fetch(IDS.last))

    error = assert_raises(AfterFour::GateC2::OwnerDecisionRecord::Failure) { assess(record) }

    assert_equal "OWNER_DECISION_DEPENDENCY_INVALID", error.code
  end

  def test_reports_ready_for_review_after_six_acceptance_decisions_without_issuing_authority
    record = template
    record.fetch("decisions").first(6).each do |entry|
      entry["owner_decision"] = owner_decision(ACCEPTANCE_OUTCOMES.fetch(entry.fetch("decision_id")))
    end

    result = assess(record)

    assert_equal "TECHNICAL_PACKAGE_VALIDATED", result.fetch("technical_status")
    assert_equal "OWNER_DECISIONS_PENDING", result.fetch("owner_decision_status")
    assert_equal "READY_FOR_OWNER_AUTHORIZATION_B_REVIEW", result.fetch("authorization_b_readiness")
    assert_equal "NOT_AUTHORIZED", result.fetch("authority")
    assert_equal [IDS.last], result.fetch("pending_decision_ids")
  end

  def test_records_seven_decisions_but_keeps_authorization_separate
    record = template
    record.fetch("decisions").each do |entry|
      entry["owner_decision"] = owner_decision(ACCEPTANCE_OUTCOMES.fetch(entry.fetch("decision_id")))
    end
    record["status"] = "OWNER_DECISIONS_RECORDED"

    result = assess(record)

    assert_equal "OWNER_DECISIONS_RECORDED", result.fetch("owner_decision_status")
    assert_equal "READY_FOR_OWNER_AUTHORIZATION_B_REVIEW", result.fetch("authorization_b_readiness")
    assert_equal "NOT_AUTHORIZED", result.fetch("authority")
    assert_equal [], result.fetch("pending_decision_ids")
    assert_equal true, result.fetch("separate_authorization_b_still_required")
  end

  def test_nonaccepting_prerequisite_blocks_authorization_b_proceed_outcome
    record = template
    record.fetch("decisions").first(6).each do |entry|
      entry["owner_decision"] = owner_decision(ACCEPTANCE_OUTCOMES.fetch(entry.fetch("decision_id")))
    end
    record.fetch("decisions").first["owner_decision"] = owner_decision("DECLINE")
    record.fetch("decisions").last["owner_decision"] = owner_decision(ACCEPTANCE_OUTCOMES.fetch(IDS.last))
    record["status"] = "OWNER_DECISIONS_RECORDED"

    error = assert_raises(AfterFour::GateC2::OwnerDecisionRecord::Failure) { assess(record) }

    assert_equal "OWNER_DECISION_DEPENDENCY_INVALID", error.code
  end

  def test_authorization_b_decline_or_defer_never_reports_ready_for_review
    %w[DECLINE_AUTHORIZATION_B DEFER_PENDING_EVIDENCE].each do |outcome|
      record = template
      record.fetch("decisions").first(6).each do |entry|
        entry["owner_decision"] = owner_decision(ACCEPTANCE_OUTCOMES.fetch(entry.fetch("decision_id")))
      end
      record.fetch("decisions").last["owner_decision"] = owner_decision(outcome)
      record["status"] = "OWNER_DECISIONS_RECORDED"

      result = assess(record)

      assert_equal "OWNER_DECISIONS_RECORDED", result.fetch("owner_decision_status")
      assert_equal "OWNER_DECISIONS_PENDING", result.fetch("authorization_b_readiness")
      assert_equal [IDS.last], result.fetch("blocking_decision_ids")
      assert_equal "NOT_AUTHORIZED", result.fetch("authority")
    end
  end

  def test_read_only_cli_reports_pending_without_mutating_inputs
    Dir.mktmpdir("owner-decision-record-test") do |directory|
      package_path = File.join(directory, "package.json")
      record_path = File.join(directory, "record.json")
      File.binwrite(package_path, package_bytes)
      File.binwrite(record_path, JSON.pretty_generate(template) + "\n")
      before = [File.binread(package_path), File.binread(record_path)]

      stdout, stderr, status = Open3.capture3(
        RbConfig.ruby,
        File.expand_path("validate-owner-decision-record.rb", __dir__),
        package_path,
        Digest::SHA256.hexdigest(package_bytes),
        record_path
      )

      assert status.success?, stderr
      assert_equal "", stderr
      assert_equal "OWNER_DECISIONS_PENDING", JSON.parse(stdout).fetch("authorization_b_readiness")
      assert_equal before, [File.binread(package_path), File.binread(record_path)]
    end
  end

  def test_read_only_cli_fails_closed_with_stable_code
    Dir.mktmpdir("owner-decision-record-test") do |directory|
      package_path = File.join(directory, "package.json")
      record_path = File.join(directory, "record.json")
      File.binwrite(package_path, package_bytes)
      File.binwrite(record_path, JSON.generate(template.merge("overall_approval" => "APPROVED")) + "\n")

      stdout, stderr, status = Open3.capture3(
        RbConfig.ruby,
        File.expand_path("validate-owner-decision-record.rb", __dir__),
        package_path,
        Digest::SHA256.hexdigest(package_bytes),
        record_path
      )

      assert_equal 20, status.exitstatus
      assert_equal "", stdout
      assert_equal "OWNER_DECISION_RECORD_INVALID\n", stderr
    end
  end
end
