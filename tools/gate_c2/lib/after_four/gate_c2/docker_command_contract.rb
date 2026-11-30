# frozen_string_literal: true

module AfterFour
  module GateC2
    class DockerCommandContract
      def postgres_create(package)
        manifest = package.manifest
        resources = manifest.fetch("resources")
        roles = manifest.fetch("roles")
        limits = manifest.fetch("limits")
        [
          "container", "create",
          "--name", resources.fetch("postgres_container"),
          "--network", resources.fetch("network"),
          "--network-alias", "postgres",
          "--read-only",
          "--cap-drop", "ALL",
          "--security-opt", "no-new-privileges",
          "--pids-limit", "256",
          "--cpus", limits.fetch("cpus").to_s,
          "--memory", limits.fetch("memory_bytes").to_s,
          "--user", VolumeProvisioner::POSTGRES_UID_GID,
          "--tmpfs", "/tmp:rw,noexec,nosuid,size=64m",
          "--tmpfs", "/var/run/postgresql:rw,noexec,nosuid,size=16m",
          "--mount", volume(resources.fetch("postgres_data_volume"), VolumeProvisioner::POSTGRES_DATA_DIRECTORY),
          "--mount", volume(resources.fetch("bootstrap_secret_volume"), "/run/secrets/after-four-gate-c2", readonly: true),
          "--mount", volume(resources.fetch("work_volume"), "/after-four/work"),
          "--env", "POSTGRES_USER=#{roles.fetch('bootstrap')}",
          "--env", "POSTGRES_DB=postgres",
          "--env", "PGDATA=#{VolumeProvisioner::POSTGRES_DATA_DIRECTORY}",
          "--env", "POSTGRES_PASSWORD_FILE=/run/secrets/after-four-gate-c2/bootstrap-password",
          package.postgres_image_digest
        ]
      end

      def runner_create(package)
        manifest = package.manifest
        resources = manifest.fetch("resources")
        limits = manifest.fetch("limits")
        [
          "container", "create",
          "--name", resources.fetch("runner_container"),
          "--network", resources.fetch("network"),
          "--read-only",
          "--cap-drop", "ALL",
          "--security-opt", "no-new-privileges",
          "--pids-limit", limits.fetch("pids").to_s,
          "--cpus", limits.fetch("cpus").to_s,
          "--memory", limits.fetch("memory_bytes").to_s,
          "--user", "10001:10001",
          "--tmpfs", "/tmp:rw,noexec,nosuid,size=128m,uid=10001,gid=10001",
          "--mount", volume(resources.fetch("contract_volume"), "/opt/after-four/contract", readonly: true),
          "--mount", volume(resources.fetch("runner_secret_volume"), "/run/secrets/after-four-gate-c2", readonly: true),
          "--mount", volume(resources.fetch("work_volume"), "/after-four/work"),
          "--mount", volume(resources.fetch("evidence_volume"), "/after-four/evidence"),
          package.runner_image_digest,
          "run-proof"
        ]
      end

      private

      def volume(source, target, readonly: false)
        value = "type=volume,source=#{source},target=#{target}"
        readonly ? "#{value},readonly" : value
      end
    end
  end
end
