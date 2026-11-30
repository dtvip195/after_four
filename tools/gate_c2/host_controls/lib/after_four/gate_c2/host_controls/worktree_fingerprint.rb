# frozen_string_literal: true

module AfterFour
  module GateC2
    module HostControls
      class WorktreeFingerprint
        SHA256 = /\A[0-9a-f]{64}\z/
        GIT_SHA = /\A[0-9a-f]{40}\z/

        def initialize(
          snapshot_source:, expected_source_commit:, expected_source_manifest_sha256:,
          expected_context_identity_sha256:, build_request_sha256:
        )
          @snapshot_source = snapshot_source
          @expected_source_commit = expected_source_commit
          @expected_source_manifest_sha256 = expected_source_manifest_sha256
          @expected_context_identity_sha256 = expected_context_identity_sha256
          @build_request_sha256 = build_request_sha256
        end

        def capture!
          reject!("WORKTREE_SOURCE_COMMIT_INVALID") unless @expected_source_commit.match?(GIT_SHA)
          reject!("WORKTREE_BUILD_REQUEST_INVALID") unless @build_request_sha256.match?(SHA256)
          reject!("WORKTREE_SOURCE_MANIFEST_INVALID") unless @expected_source_manifest_sha256.match?(SHA256)
          reject!("WORKTREE_CONTEXT_IDENTITY_INVALID") unless @expected_context_identity_sha256.match?(SHA256)
          before = @snapshot_source.snapshot
          validate_snapshot!(before)
          after = @snapshot_source.snapshot
          reject!("WORKTREE_MUTATED_DURING_CAPTURE") unless before == after

          evidence = {
            "schema_version" => "after-four-gate-c2-worktree-fingerprint-v1",
            "status" => "COMPLETE",
            "build_request_sha256" => @build_request_sha256,
            "source_commit" => @expected_source_commit,
            "snapshot" => before
          }
          evidence["fingerprint_sha256"] = Digest::SHA256.hexdigest(JSON.generate(evidence) + "\n")
          evidence
        end

        private

        def validate_snapshot!(value)
          reject!("WORKTREE_REPOSITORY_METADATA_MISSING") unless value.fetch("repository_identity", nil).is_a?(String)
          reject!("WORKTREE_SOURCE_COMMIT_MISMATCH") unless value.fetch("source_commit", nil) == @expected_source_commit
          reject!("WORKTREE_INDEX_DIRTY") unless value.fetch("staged_changes", []).empty?
          reject!("WORKTREE_TRACKED_DIRTY") unless value.fetch("unstaged_changes", []).empty?
          reject!("WORKTREE_UNTRACKED_BUILD_INPUT") unless value.fetch("untracked_build_paths", []).empty?
          reject!("WORKTREE_SYMLINK_INVALID") unless value.fetch("symlinks", []).empty?
          reject!("WORKTREE_SOURCE_MANIFEST_MISMATCH") unless value.fetch("context_source_manifest_sha256", nil) == @expected_source_manifest_sha256
          reject!("WORKTREE_CONTEXT_IDENTITY_MISMATCH") unless value.fetch("context_identity_sha256", nil) == @expected_context_identity_sha256
          reject!("WORKTREE_CONTEXT_SOURCE_COMMIT_MISMATCH") unless value.fetch("context_source_commit", nil) == @expected_source_commit
          %w[index_sha256 tracked_inventory_sha256 tracked_worktree_sha256 context_source_manifest_sha256 context_identity_sha256].each do |key|
            reject!("WORKTREE_FINGERPRINT_FIELD_INVALID") unless value.fetch(key, nil)&.match?(SHA256)
          end
        end

        def reject!(code)
          raise Failure, code
        end
      end

      class GitWorktreeSnapshotSource
        SELECTED_PATHS = %w[.dockerignore backend tools/gate_c2].freeze

        def initialize(repository_root:, context_root:, source_commit:)
          @repository_root = Pathname(repository_root).expand_path.realpath
          @context_root = Pathname(context_root).expand_path.realpath
          @source_commit = source_commit
        end

        def snapshot
          tracked_paths = git("ls-files", "--", *SELECTED_PATHS).lines(chomp: true).sort
          symlinks, worktree_lines = inventory_worktree(tracked_paths)
          identity_path = @context_root.join("BUILD_CONTEXT_IDENTITY.json")
          manifest_path = @context_root.join("SOURCE_SHA256SUMS")
          identity = JSON.parse(identity_path.binread)
          {
            "repository_identity" => repository_identity,
            "head" => git("rev-parse", "HEAD").strip,
            "source_commit" => git("rev-parse", "#{@source_commit}^{commit}").strip,
            "index_sha256" => Digest::SHA256.hexdigest(git("ls-files", "-s", "--", *SELECTED_PATHS)),
            "tracked_inventory_sha256" => Digest::SHA256.hexdigest(git("ls-tree", "-r", @source_commit, "--", *SELECTED_PATHS)),
            "tracked_worktree_sha256" => Digest::SHA256.hexdigest(worktree_lines.join),
            "staged_changes" => git("diff", "--cached", "--name-only", "--", *SELECTED_PATHS).lines(chomp: true).sort,
            "unstaged_changes" => git("diff", @source_commit, "--name-only", "--", *SELECTED_PATHS).lines(chomp: true).sort,
            "untracked_build_paths" => git("ls-files", "--others", "--exclude-standard", "--", *SELECTED_PATHS).lines(chomp: true).sort,
            "ignored_build_paths" => git("ls-files", "--others", "--ignored", "--exclude-standard", "--", *SELECTED_PATHS).lines(chomp: true).sort,
            "submodules" => git_optional("submodule", "status", "--recursive").lines(chomp: true).sort,
            "symlinks" => symlinks,
            "context_source_manifest_sha256" => Digest::SHA256.file(manifest_path).hexdigest,
            "context_identity_sha256" => Digest::SHA256.file(identity_path).hexdigest,
            "context_source_commit" => identity.fetch("source_commit"),
            "environment" => environment_identity
          }
        rescue Errno::ENOENT, JSON::ParserError, KeyError
          raise Failure, "WORKTREE_REPOSITORY_METADATA_MISSING"
        end

        private

        def inventory_worktree(paths)
          symlinks = []
          lines = paths.map do |relative|
            path = @repository_root.join(relative)
            stat = path.lstat
            if stat.symlink?
              target = path.readlink.to_s
              symlinks << { "path" => relative, "target" => target }
              digest = Digest::SHA256.hexdigest(target)
            else
              digest = Digest::SHA256.file(path).hexdigest
            end
            "#{relative}\0#{format('%04o', stat.mode & 0o777)}\0#{digest}\n"
          end
          [symlinks, lines]
        end

        def repository_identity
          remote = git_optional("remote", "get-url", "origin").strip
          Digest::SHA256.hexdigest("#{@repository_root}\0#{remote}")
        end

        def environment_identity
          {
            "git_version" => capture("git", "--version").strip,
            "docker_version" => capture_optional("docker", "version", "--format", "{{.Client.Version}}").strip,
            "ruby_version" => RUBY_VERSION
          }
        end

        def git(*arguments)
          stdout, stderr, status = Open3.capture3("git", "-C", @repository_root.to_s, *arguments)
          raise Failure, "WORKTREE_GIT_COMMAND_FAILED" unless status.success?
          stdout
        end

        def git_optional(*arguments)
          stdout, = Open3.capture3("git", "-C", @repository_root.to_s, *arguments)
          stdout
        end

        def capture(*arguments)
          stdout, _stderr, status = Open3.capture3(*arguments)
          raise Failure, "WORKTREE_TOOL_UNAVAILABLE" unless status.success?
          stdout
        end

        def capture_optional(*arguments)
          stdout, = Open3.capture3(*arguments)
          stdout.empty? ? "UNAVAILABLE" : stdout
        end
      end
    end
  end
end
