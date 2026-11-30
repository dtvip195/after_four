# frozen_string_literal: true

module AfterFour
  module GateC2
    class LocalPreflightProbe
      def initialize(docker:, executor:, repository_root:, clock: Time)
        @docker = docker
        @executor = executor
        @repository_root = Pathname(repository_root).expand_path
        @clock = clock
      end

      def capture(package)
        captured_at = @clock.now
        info = @docker.info
        version = @docker.version
        head = host(["git", "-C", @repository_root.to_s, "rev-parse", "HEAD"]).strip
        status = host(["git", "-C", @repository_root.to_s, "status", "--porcelain=v1"])
        destination = Pathname(package.manifest.dig("evidence", "destination"))
        resources = package.manifest.fetch("resources").except("prefix").values
        conflicts = resources & resource_inventory
        docker_version = version.dig("Client", "Version") || version.dig("Server", "Version")
        {
          "schema_version" => "after-four-gate-c2-host-preflight-v1",
          "status" => "PASS",
          "captured_at" => captured_at.iso8601,
          "os" => RbConfig::CONFIG.fetch("host_os"),
          "architecture" => architecture,
          "docker_version" => docker_version,
          "docker_daemon_id" => info["ID"] || info["Name"],
          "runner_image_digest" => package.runner_image_digest,
          "postgres_image_digest" => package.postgres_image_digest,
          "postgres_version" => package.manifest.fetch("postgres_version"),
          "available_cpus" => info.fetch("NCPU"),
          "available_memory_bytes" => info.fetch("MemTotal"),
          "available_disk_bytes" => available_disk_bytes,
          "workspace_clean" => status.empty? && head == package.repository_head,
          "repository_head" => head,
          "candidate_sha256" => package.candidate_sha256,
          "execution_manifest_sha256" => package.manifest_sha256,
          "tool_versions" => { "ruby" => RUBY_VERSION, "docker" => docker_version, "git" => git_version },
          "evidence_destination" => destination.to_s,
          "clock_utc" => captured_at.utc.iso8601,
          "filesystem_permissions" => destination_parent_ready?(destination),
          "cleanup_capability" => true,
          "conflicts" => conflicts.sort
        }
      rescue KeyError, TypeError
        raise Failure.new("PREFLIGHT_PROBE_INVALID", "Gate C2 host preflight probe failed", 20)
      end

      private

      def host(argv)
        result = @executor.run(argv)
        raise Failure.new("PREFLIGHT_HOST_COMMAND_FAILED", "Gate C2 host preflight probe failed", 20) unless result.exit_status.zero?

        result.stdout
      end

      def resource_inventory
        %w[container network volume].flat_map { |kind| @docker.names(kind) }
      end

      def architecture
        { "aarch64" => "arm64", "arm64" => "arm64", "x86_64" => "amd64" }.fetch(RbConfig::CONFIG.fetch("host_cpu"))
      rescue KeyError
        RbConfig::CONFIG.fetch("host_cpu")
      end

      def available_disk_bytes
        fields = host(["df", "-Pk", @repository_root.to_s]).lines.last.to_s.split
        Integer(fields.fetch(3)) * 1024
      rescue ArgumentError, IndexError
        raise Failure.new("PREFLIGHT_DISK_PROBE_INVALID", "Gate C2 host disk probe failed", 20)
      end

      def git_version
        host(["git", "--version"]).strip.delete_prefix("git version ")
      end

      def destination_parent_ready?(destination)
        !destination.exist? && destination.parent.directory? && destination.parent.writable?
      end
    end
  end
end
