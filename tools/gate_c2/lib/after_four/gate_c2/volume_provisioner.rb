# frozen_string_literal: true

module AfterFour
  module GateC2
    class VolumeProvisioner
      POSTGRES_UID_GID = "999:999"
      RUNNER_UID_GID = "10001:10001"
      POSTGRES_DATA_DIRECTORY = "/var/lib/postgresql/18/docker"
      VOLUME_NAME = /\A[a-zA-Z0-9][a-zA-Z0-9_.-]{0,127}\z/

      def initialize(docker:, image:)
        @docker = docker
        @image = image
      end

      def provision_postgres!(volume)
        validate_volume!(volume)
        provision(
          volume,
          POSTGRES_DATA_DIRECTORY,
          "chmod 0700 /var/lib/postgresql/18/docker; chown 999:999 /var/lib/postgresql/18/docker"
        )
        actual = inspect_layout(volume, POSTGRES_DATA_DIRECTORY, [POSTGRES_DATA_DIRECTORY])
        reject!("POSTGRES_DATA_LAYOUT_INVALID") unless actual == ["999:999:700:#{POSTGRES_DATA_DIRECTORY}"]

        true
      end

      def provision_work!(volume)
        validate_volume!(volume)
        provision(
          volume,
          "/after-four/work",
          "chmod 0711 /after-four/work; install -d -o 10001 -g 10001 -m 0700 /after-four/work/home"
        )
        actual = inspect_layout(volume, "/after-four/work", ["/after-four/work", "/after-four/work/home"])
        expected = [
          "0:0:711:/after-four/work",
          "10001:10001:700:/after-four/work/home"
        ]
        reject!("WORK_VOLUME_LAYOUT_INVALID") unless actual == expected

        true
      end

      def stage_inventory!(volume, bytes)
        validate_volume!(volume)
        reject!("DATABASE_INVENTORY_BYTES_INVALID") unless bytes.is_a?(String) && !bytes.empty?
        script = "set -eu; umask 077; cat > /after-four/work/$1; chmod $3 /after-four/work/$1; chown $2 /after-four/work/$1"
        @docker.run([
          "run", "--rm", "--interactive", "--network", "none", "--read-only", "--cap-drop", "ALL",
          "--cap-add", "CHOWN", "--security-opt", "no-new-privileges",
          "--pids-limit", "64", "--cpus", "1", "--memory", "134217728",
          "--mount", "type=volume,source=#{volume},target=/after-four/work", "--entrypoint", "/bin/sh",
          @image, "-ceu", script, "stage", "database-pool.json", RUNNER_UID_GID, "0600"
        ], input: bytes)
        true
      end

      private

      def provision(volume, target, script)
        @docker.run([
          "run", "--rm", "--network", "none", "--read-only", "--cap-drop", "ALL",
          "--cap-add", "CHOWN", "--security-opt", "no-new-privileges", "--pids-limit", "64",
          "--cpus", "1", "--memory", "134217728", "--user", "0:0",
          "--mount", "type=volume,source=#{volume},target=#{target}",
          "--entrypoint", "/bin/sh", @image, "-ceu", script
        ])
      end

      def inspect_layout(volume, target, paths)
        result = @docker.run([
          "run", "--rm", "--network", "none", "--read-only", "--cap-drop", "ALL",
          "--security-opt", "no-new-privileges", "--pids-limit", "64", "--cpus", "1",
          "--memory", "134217728", "--mount", "type=volume,source=#{volume},target=#{target},readonly",
          "--entrypoint", "stat", @image, "-c", "%u:%g:%a:%n", *paths
        ])
        result.stdout.lines(chomp: true)
      end

      def validate_volume!(volume)
        reject!("VOLUME_NAME_INVALID") unless volume.is_a?(String) && volume.match?(VOLUME_NAME)
      end

      def reject!(code)
        raise Failure.new(code, "Gate C2 volume provisioning rejected", 30)
      end
    end
  end
end
