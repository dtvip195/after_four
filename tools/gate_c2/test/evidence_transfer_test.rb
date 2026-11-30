# frozen_string_literal: true

require_relative "test_helper"

class EvidenceTransferTest < Minitest::Test
  def test_transfers_the_exact_finalized_set_and_verifies_destination_hashes
    Dir.mktmpdir do |directory|
      source = File.join(directory, "finalized")
      destination = File.join(directory, "destination")
      Dir.mkdir(source)
      File.binwrite(File.join(source, "proof.json"), "{\"status\":\"PASS\"}\n")
      proof_sha = Digest::SHA256.file(File.join(source, "proof.json")).hexdigest
      manifest = "#{proof_sha}  proof.json\n"
      File.binwrite(File.join(source, "MANIFEST.sha256"), manifest)
      manifest_sha = Digest::SHA256.hexdigest(manifest)

      evidence = AfterFour::GateC2::EvidenceTransfer.new.transfer_and_verify!(
        source: source,
        destination: destination,
        expected_manifest_sha256: manifest_sha,
        execution_id: "synthetic-execution"
      )

      assert_equal "PASS", evidence.fetch("status")
      assert_equal proof_sha, Digest::SHA256.file(File.join(destination, "proof.json")).hexdigest
      assert_equal manifest_sha, evidence.fetch("manifest_sha256")
      assert_equal "synthetic-execution", evidence.fetch("execution_id")
    end
  end

  def test_rejects_corruption_symlinks_and_destination_overwrite
    Dir.mktmpdir do |directory|
      source = File.join(directory, "finalized")
      destination = File.join(directory, "destination")
      Dir.mkdir(source)
      File.binwrite(File.join(source, "proof.json"), "original\n")
      File.binwrite(File.join(source, "MANIFEST.sha256"), "#{'0' * 64}  proof.json\n")

      assert_gate_failure("TRANSFER_SOURCE_HASH_MISMATCH") do
        AfterFour::GateC2::EvidenceTransfer.new.transfer_and_verify!(
          source: source,
          destination: destination,
          expected_manifest_sha256: Digest::SHA256.file(File.join(source, "MANIFEST.sha256")).hexdigest,
          execution_id: "synthetic-execution"
        )
      end

      File.delete(File.join(source, "proof.json"))
      File.symlink("MANIFEST.sha256", File.join(source, "proof.json"))
      assert_gate_failure("TRANSFER_SOURCE_ENTRY_INVALID") do
        AfterFour::GateC2::EvidenceTransfer.new.transfer_and_verify!(
          source: source,
          destination: destination,
          expected_manifest_sha256: Digest::SHA256.file(File.join(source, "MANIFEST.sha256")).hexdigest,
          execution_id: "synthetic-execution"
        )
      end

      File.delete(File.join(source, "proof.json"))
      File.binwrite(File.join(source, "proof.json"), "original\n")
      proof_sha = Digest::SHA256.file(File.join(source, "proof.json")).hexdigest
      File.binwrite(File.join(source, "MANIFEST.sha256"), "#{proof_sha}  proof.json\n")
      Dir.mkdir(destination)
      assert_gate_failure("TRANSFER_DESTINATION_EXISTS") do
        AfterFour::GateC2::EvidenceTransfer.new.transfer_and_verify!(
          source: source,
          destination: destination,
          expected_manifest_sha256: Digest::SHA256.file(File.join(source, "MANIFEST.sha256")).hexdigest,
          execution_id: "synthetic-execution"
        )
      end
    end
  end
end
