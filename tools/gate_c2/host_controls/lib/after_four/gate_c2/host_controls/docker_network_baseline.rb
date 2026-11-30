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
            "options" => value.fetch("Options") || {}, "labels" => value.fetch("Labels") || {},
            "ipam" => value.fetch("IPAM")
          }
        end

        def validate!(value)
          raise Failure, "DOCKER_NETWORK_BASELINE_INVALID" unless value.is_a?(Hash)
          raise Failure, "DOCKER_NETWORK_BASELINE_INVALID" unless value.fetch("schema_version", nil) == "after-four-docker-network-baseline-v1"
          raise Failure, "DOCKER_NETWORK_BASELINE_INVALID" unless value.fetch("networks", nil).is_a?(Array)
        end

        def sha(value)
          Digest::SHA256.hexdigest(JSON.generate(value) + "\n")
        end
      end
    end
  end
end
