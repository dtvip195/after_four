# frozen_string_literal: true

require_relative "test_helper"

class EvidenceSetTest < Minitest::Test
  def test_writes_only_allowlisted_flat_artifacts_and_finalizes_once
    Dir.mktmpdir do |directory|
      evidence = AfterFour::GateC2::EvidenceSet.new(base: directory, required: %w[first.json second.json])
      evidence.write_json("first.json", "status" => "PASS")
      evidence.write_json("second.json", "status" => "PASS")
      finalized = evidence.finalize!

      assert File.file?(finalized.join("MANIFEST.sha256"))
      assert_gate_failure("EVIDENCE_ALREADY_FINALIZED") { evidence.finalize! }
      assert_gate_failure("EVIDENCE_OVERWRITE_REJECTED") { evidence.write_json("first.json", "status" => "PASS") }
      FileUtils.chmod_R(0o700, directory)
    end
  end

  def test_rejects_missing_extra_nested_and_symlinked_artifacts
    Dir.mktmpdir do |directory|
      evidence = AfterFour::GateC2::EvidenceSet.new(base: directory, required: %w[first.json])
      assert_gate_failure("EVIDENCE_ARTIFACT_SET_INVALID") { evidence.finalize! }
      assert_gate_failure("EVIDENCE_NAME_INVALID") { evidence.write_json("../escape.json", {}) }
      evidence.write_json("first.json", {})
      File.binwrite(File.join(directory, "work", "extra.json"), "{}\n")
      assert_gate_failure("EVIDENCE_ARTIFACT_SET_INVALID") { evidence.finalize! }
    end
  end
end
