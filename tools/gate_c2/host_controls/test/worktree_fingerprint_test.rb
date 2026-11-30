# frozen_string_literal: true

require_relative "test_helper"

class WorktreeFingerprintTest < Minitest::Test
  SOURCE_COMMIT = "1" * 40
  REQUEST_SHA = "2" * 64
  SOURCE_MANIFEST_SHA = "7" * 64
  CONTEXT_SHA = "8" * 64

  class SnapshotSource
    attr_reader :calls

    def initialize(snapshots)
      @snapshots = snapshots
      @calls = 0
    end

    def snapshot
      value = @snapshots.fetch([@calls, @snapshots.length - 1].min)
      @calls += 1
      Marshal.load(Marshal.dump(value))
    end
  end

  def stable_snapshot(overrides = {})
    {
      "repository_identity" => "repo:synthetic",
      "head" => "3" * 40,
      "source_commit" => SOURCE_COMMIT,
      "index_sha256" => "4" * 64,
      "tracked_inventory_sha256" => "5" * 64,
      "tracked_worktree_sha256" => "6" * 64,
      "staged_changes" => [],
      "unstaged_changes" => [],
      "untracked_build_paths" => [],
      "ignored_build_paths" => ["backend/coverage/"],
      "submodules" => [],
      "symlinks" => [],
      "context_source_manifest_sha256" => "7" * 64,
      "context_identity_sha256" => "8" * 64,
      "context_source_commit" => SOURCE_COMMIT,
      "environment" => { "git_version" => "git version synthetic", "docker_version" => "29.8.0" }
    }.merge(overrides)
  end

  def test_emits_deterministic_complete_fingerprint_bound_to_request
    snapshot = stable_snapshot
    source = SnapshotSource.new([snapshot, snapshot])
    fingerprint = AfterFour::GateC2::HostControls::WorktreeFingerprint.new(
      snapshot_source: source,
      expected_source_commit: SOURCE_COMMIT,
      expected_source_manifest_sha256: SOURCE_MANIFEST_SHA,
      expected_context_identity_sha256: CONTEXT_SHA,
      build_request_sha256: REQUEST_SHA
    ).capture!

    assert_equal "COMPLETE", fingerprint.fetch("status")
    assert_equal REQUEST_SHA, fingerprint.fetch("build_request_sha256")
    assert_equal SOURCE_COMMIT, fingerprint.fetch("source_commit")
    assert_equal ["backend/coverage/"], fingerprint.dig("snapshot", "ignored_build_paths")
    assert_equal [], fingerprint.dig("snapshot", "untracked_build_paths")
    assert_equal [], fingerprint.dig("snapshot", "submodules")
    assert_match(/\A[0-9a-f]{64}\z/, fingerprint.fetch("fingerprint_sha256"))
    assert_equal 2, source.calls
  end

  def test_fails_closed_for_mutation_dirty_index_untracked_input_symlink_or_missing_metadata
    cases = [
      ["WORKTREE_MUTATED_DURING_CAPTURE", [stable_snapshot, stable_snapshot("index_sha256" => "9" * 64)]],
      ["WORKTREE_MUTATED_DURING_CAPTURE", [stable_snapshot, stable_snapshot("tracked_worktree_sha256" => "9" * 64)]],
      ["WORKTREE_INDEX_DIRTY", [stable_snapshot("staged_changes" => ["tools/gate_c2/x.rb"])]],
      ["WORKTREE_TRACKED_DIRTY", [stable_snapshot("unstaged_changes" => ["tools/gate_c2/x.rb"])]],
      ["WORKTREE_UNTRACKED_BUILD_INPUT", [stable_snapshot("untracked_build_paths" => ["tools/gate_c2/x.rb"])]],
      ["WORKTREE_SYMLINK_INVALID", [stable_snapshot("symlinks" => [{ "path" => "backend/link", "target" => "/tmp/x" }])]],
      ["WORKTREE_CONTEXT_IDENTITY_MISMATCH", [stable_snapshot("context_identity_sha256" => "9" * 64)]],
      ["WORKTREE_SOURCE_MANIFEST_MISMATCH", [stable_snapshot("context_source_manifest_sha256" => "9" * 64)]],
      ["WORKTREE_CONTEXT_SOURCE_COMMIT_MISMATCH", [stable_snapshot("context_source_commit" => "9" * 40)]],
      ["WORKTREE_MUTATED_DURING_CAPTURE", [stable_snapshot, stable_snapshot("submodules" => ["+abc module"]) ]],
      ["WORKTREE_MUTATED_DURING_CAPTURE", [stable_snapshot, stable_snapshot("ignored_build_paths" => ["backend/tmp/new-input"]) ]],
      ["WORKTREE_REPOSITORY_METADATA_MISSING", [stable_snapshot("repository_identity" => nil)]]
    ]

    cases.each do |code, snapshots|
      error = assert_raises(AfterFour::GateC2::HostControls::Failure) do
        AfterFour::GateC2::HostControls::WorktreeFingerprint.new(
          snapshot_source: SnapshotSource.new(snapshots),
          expected_source_commit: SOURCE_COMMIT,
          expected_source_manifest_sha256: SOURCE_MANIFEST_SHA,
          expected_context_identity_sha256: CONTEXT_SHA,
          build_request_sha256: REQUEST_SHA
        ).capture!
      end
      assert_equal code, error.code
    end
  end
end
