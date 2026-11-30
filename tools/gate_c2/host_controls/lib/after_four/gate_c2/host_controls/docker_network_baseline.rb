# frozen_string_literal: true

module AfterFour
  module GateC2
    module HostControls
      module DockerNetworkBaseline
        module_function

        def capture(docker:)
          networks = docker.names("network").map do |name|
            values = docker.json(["network", "inspect", name])
            raise Failure, "DOCKER_NETWORK_INSPECT_INVALID" unless values.is_a?(Array) && values.one?
            normalize(values.first)
          end.sort_by { |entry| [entry.fetch("name"), entry.fetch("id")] }
          info = docker.info
          {
            "schema_version" => "after-four-docker-network-baseline-v1",
            "daemon" => {
              "server_version" => info.fetch("ServerVersion"),
              "operating_system" => info.fetch("OperatingSystem"),
              "docker_root_dir_sha256" => Digest::SHA256.hexdigest(info.fetch("DockerRootDir", "UNAVAILABLE"))
            },
            "networks" => networks
          }
        rescue KeyError
          raise Failure, "DOCKER_NETWORK_INSPECT_INVALID"
        end

        def verify!(before:, after:)
          validate!(before)
          validate!(after)
          changes = before == after ? [] : [{ "before_sha256" => sha(before), "after_sha256" => sha(after) }]
          raise Failure, "DOCKER_NETWORK_BASELINE_CHANGED" unless changes.empty?
          { "status" => "PASS", "unexpected_changes" => changes, "baseline_sha256" => sha(before) }
        end

        def normalize(value)
          {
            "id" => value.fetch("Id"), "name" => value.fetch("Name"), "driver" => value.fetch("Driver"),
            "scope" => value.fetch("Scope"), "internal" => value.fetch("Internal"),
            "attachable" => value.fetch("Attachable"), "ingress" => value.fetch("Ingress"),
            "created" => value.fetch("Created"), "config_only" => value.fetch("ConfigOnly", false),
            "config_from" => value.fetch("ConfigFrom", {}) || {},
            "options" => value.fetch("Options") || {}, "labels" => value.fetch("Labels") || {},
            "ipam" => value.fetch("IPAM"), "containers" => value.fetch("Containers", {}) || {}
          }
        end

        def validate!(value)
          raise Failure, "DOCKER_NETWORK_BASELINE_INVALID" unless value.is_a?(Hash)
          raise Failure, "DOCKER_NETWORK_BASELINE_INVALID" unless value.fetch("schema_version", nil) == "after-four-docker-network-baseline-v1"
          daemon = value.fetch("daemon", nil)
          valid_daemon = daemon.is_a?(Hash)
          valid_daemon &&= daemon.values_at("server_version", "operating_system").all? { |entry| entry.is_a?(String) && !entry.empty? }
          valid_daemon &&= daemon.fetch("docker_root_dir_sha256", nil)&.match?(/\A[0-9a-f]{64}\z/)
          raise Failure, "DOCKER_NETWORK_BASELINE_INVALID" unless valid_daemon
          networks = value.fetch("networks", nil)
          raise Failure, "DOCKER_NETWORK_BASELINE_INVALID" unless networks.is_a?(Array)
          raise Failure, "DOCKER_NETWORK_BASELINE_INVALID" unless networks.all? { |network| valid_network?(network) }
        end

        def valid_network?(network)
          return false unless network.is_a?(Hash)
          strings = network.values_at("id", "name", "driver", "scope", "created")
          return false unless strings.all? { |entry| entry.is_a?(String) && !entry.empty? }
          return false unless %w[internal attachable ingress config_only].all? { |key| [true, false].include?(network.fetch(key, nil)) }
          %w[config_from options labels ipam containers].all? { |key| network.fetch(key, nil).is_a?(Hash) }
        end

        def sha(value)
          Digest::SHA256.hexdigest(JSON.generate(value) + "\n")
        end
      end
    end
  end
end
