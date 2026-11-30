# frozen_string_literal: true

module AfterFour
  module GateC2
    module HostControls
      module DockerNetworkBaseline
        module_function

        SHA256 = /\A[0-9a-f]{64}\z/
        PHASES = %w[PRE_BUILD POST_BUILD].freeze

        def capture(docker:, build_request_sha256:, phase:, captured_at: Time.now.utc.iso8601(6))
          raise Failure, "DOCKER_NETWORK_BINDING_INVALID" unless build_request_sha256.match?(SHA256)
          raise Failure, "DOCKER_NETWORK_PHASE_INVALID" unless PHASES.include?(phase)
          Time.iso8601(captured_at)
          names_before = docker.names("network").sort
          networks = names_before.map do |name|
            values = docker.json(["network", "inspect", name])
            raise Failure, "DOCKER_NETWORK_INSPECT_INVALID" unless values.is_a?(Array) && values.one?
            normalize(values.first)
          end.sort_by { |entry| [entry.fetch("name"), entry.fetch("id")] }
          names_after = docker.names("network").sort
          raise Failure, "DOCKER_NETWORK_MUTATED_DURING_CAPTURE" unless names_before == names_after
          info = docker.info
          {
            "schema_version" => "after-four-docker-network-baseline-v1",
            "build_request_sha256" => build_request_sha256,
            "phase" => phase,
            "captured_at" => captured_at,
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
          raise Failure, "DOCKER_NETWORK_BINDING_MISMATCH" unless before.fetch("build_request_sha256") == after.fetch("build_request_sha256")
          raise Failure, "DOCKER_NETWORK_PHASE_INVALID" unless before.fetch("phase") == "PRE_BUILD" && after.fetch("phase") == "POST_BUILD"
          raise Failure, "DOCKER_NETWORK_CHRONOLOGY_INVALID" unless Time.iso8601(after.fetch("captured_at")) > Time.iso8601(before.fetch("captured_at"))
          before_state = before.values_at("daemon", "networks")
          after_state = after.values_at("daemon", "networks")
          changes = before_state == after_state ? [] : [{ "before_sha256" => sha(before_state), "after_sha256" => sha(after_state) }]
          raise Failure, "DOCKER_NETWORK_BASELINE_CHANGED" unless changes.empty?
          {
            "status" => "PASS", "build_request_sha256" => before.fetch("build_request_sha256"),
            "pre_captured_at" => before.fetch("captured_at"), "post_captured_at" => after.fetch("captured_at"),
            "unexpected_changes" => changes, "pre_baseline_sha256" => sha(before), "post_baseline_sha256" => sha(after)
          }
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
          raise Failure, "DOCKER_NETWORK_BASELINE_INVALID" unless value.fetch("build_request_sha256", nil)&.match?(SHA256)
          raise Failure, "DOCKER_NETWORK_BASELINE_INVALID" unless PHASES.include?(value.fetch("phase", nil))
          Time.iso8601(value.fetch("captured_at"))
          daemon = value.fetch("daemon", nil)
          valid_daemon = daemon.is_a?(Hash)
          valid_daemon &&= daemon.values_at("server_version", "operating_system").all? { |entry| entry.is_a?(String) && !entry.empty? }
          valid_daemon &&= daemon.fetch("docker_root_dir_sha256", nil)&.match?(/\A[0-9a-f]{64}\z/)
          raise Failure, "DOCKER_NETWORK_BASELINE_INVALID" unless valid_daemon
          networks = value.fetch("networks", nil)
          raise Failure, "DOCKER_NETWORK_BASELINE_INVALID" unless networks.is_a?(Array)
          raise Failure, "DOCKER_NETWORK_BASELINE_INVALID" unless networks.all? { |network| valid_network?(network) }
        rescue ArgumentError, KeyError
          raise Failure, "DOCKER_NETWORK_BASELINE_INVALID"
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
