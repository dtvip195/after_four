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
          detected_changes = changes(before: before, after: after)
          unless detected_changes.empty?
            raise Failure.new("DOCKER_NETWORK_BASELINE_CHANGED", details: { "changes" => detected_changes })
          end
          {
            "status" => "PASS", "build_request_sha256" => before.fetch("build_request_sha256"),
            "pre_captured_at" => before.fetch("captured_at"), "post_captured_at" => after.fetch("captured_at"),
            "unexpected_changes" => detected_changes,
            "pre_state_sha256" => canonical_sha256(before.values_at("daemon", "networks")),
            "post_state_sha256" => canonical_sha256(after.values_at("daemon", "networks")),
            "pre_baseline_sha256" => canonical_sha256(before),
            "post_baseline_sha256" => canonical_sha256(after)
          }
        end

        def changes(before:, after:)
          validate!(before)
          validate!(after)
          detected = []
          if before.fetch("daemon") != after.fetch("daemon")
            detected << change(
              "DAEMON_IDENTITY_CHANGED", "daemon",
              before.fetch("daemon"), after.fetch("daemon")
            )
          end

          before_by_name = before.fetch("networks").to_h { |network| [network.fetch("name"), network] }
          after_by_name = after.fetch("networks").to_h { |network| [network.fetch("name"), network] }
          (before_by_name.keys | after_by_name.keys).sort.each do |name|
            previous = before_by_name[name]
            current = after_by_name[name]
            if previous.nil?
              detected << change("NETWORK_ADDED", name, nil, current)
            elsif current.nil?
              detected << change("NETWORK_DELETED", name, previous, nil)
            elsif previous.fetch("id") != current.fetch("id") || previous.fetch("created") != current.fetch("created")
              detected << change("NETWORK_REPLACED", name, previous, current)
            elsif previous != current
              detected << change("NETWORK_CONFIGURATION_CHANGED", name, previous, current)
            end
          end
          detected
        end

        def change(type, name, before, after)
          {
            "type" => type,
            "name" => name,
            "attribution" => "UNEXPLAINED",
            "before_sha256" => before && canonical_sha256(before),
            "after_sha256" => after && canonical_sha256(after)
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
          names = networks.map { |network| network.fetch("name") }
          ids = networks.map { |network| network.fetch("id") }
          raise Failure, "DOCKER_NETWORK_BASELINE_INVALID" unless names.uniq.length == names.length && ids.uniq.length == ids.length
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

        def canonical_sha256(value)
          Digest::SHA256.hexdigest(JSON.generate(canonicalize(value)) + "\n")
        end

        def canonicalize(value)
          case value
          when Hash
            value.keys.sort.to_h { |key| [key, canonicalize(value.fetch(key))] }
          when Array
            value.map { |entry| canonicalize(entry) }
          else
            value
          end
        end
      end
    end
  end
end
