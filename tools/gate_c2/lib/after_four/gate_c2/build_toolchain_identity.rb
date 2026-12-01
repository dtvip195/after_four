# frozen_string_literal: true

module AfterFour
  module GateC2
    module BuildToolchainIdentity
      SHA256 = /\A[0-9a-f]{64}\z/
      module_function

      def capture(docker: DockerCLI.new, executor: ProcessExecutor.new, captured_at: Time.now.utc.iso8601(6))
        Time.iso8601(captured_at)
        docker_version = docker.version
        buildx_version = successful_output(executor.run(["docker", "buildx", "version"]))
        buildx_list = successful_output(executor.run(["docker", "buildx", "ls", "--format", "{{json .}}"]))
        builders = buildx_list.lines(chomp: true).reject(&:empty?).map do |line|
          JSON.parse(line, allow_duplicate_key: false)
        end
        # Docker Desktop/buildx 0.37 can emit the same current context twice.
        # Collapse byte-equivalent parsed rows, but retain fail-closed behavior
        # when more than one distinct current builder is reported.
        builder = builders.select { |entry| entry.fetch("Current", false) }.uniq
        reject!("BUILD_TOOLCHAIN_IDENTITY_INVALID") unless builder.one?
        builder = builder.fetch(0)
        nodes = builder.fetch("Nodes")
        reject!("BUILD_TOOLCHAIN_IDENTITY_INVALID") unless nodes.is_a?(Array) && nodes.one?
        node = nodes.fetch(0)
        match = buildx_version.strip.match(/\Agithub\.com\/docker\/buildx v([^ ]+) ([0-9a-f]+)\z/)
        reject!("BUILD_TOOLCHAIN_IDENTITY_INVALID") unless match
        client = docker_version.fetch("Client")
        server = docker_version.fetch("Server")
        value = {
          "schema_version" => "after-four-gate-c2-build-toolchain-identity-v1",
          "captured_at" => captured_at,
          "docker" => {
            "client" => docker_component(client),
            "server" => docker_component(server).merge(
              "platform_name" => server.fetch("Platform").fetch("Name")
            )
          },
          "buildx" => { "version" => match[1], "git_commit" => match[2] },
          "builder" => {
            "name" => builder.fetch("Name"), "driver" => builder.fetch("Driver"),
            "node_name" => node.fetch("Name"), "endpoint" => node.fetch("Endpoint"),
            "status" => node.fetch("Status"), "buildkit_version" => node.fetch("Version"),
            "worker_ids" => node.fetch("IDs").sort,
            "worker_labels" => node.fetch("Labels").keys.sort.to_h { |key| [key, node.fetch("Labels").fetch(key)] },
            "platforms" => node.fetch("Platforms").sort
          }
        }
        validate_value!(value)
        value
      rescue JSON::ParserError, KeyError, ArgumentError, TypeError
        reject!("BUILD_TOOLCHAIN_IDENTITY_INVALID")
      end

      def validate!(bytes:, expected_sha256:)
        reject!("BUILD_TOOLCHAIN_IDENTITY_HASH_MISMATCH") unless
          expected_sha256.match?(SHA256) && Digest::SHA256.hexdigest(bytes) == expected_sha256
        value = JSON.parse(bytes, allow_duplicate_key: false)
        reject!("BUILD_TOOLCHAIN_IDENTITY_INVALID") unless bytes == JSON.generate(value) + "\n"
        validate_value!(value)
        true
      rescue JSON::ParserError, KeyError, ArgumentError, TypeError
        reject!("BUILD_TOOLCHAIN_IDENTITY_INVALID")
      end

      def validate_value!(value)
        reject!("BUILD_TOOLCHAIN_IDENTITY_INVALID") unless
          value.is_a?(Hash) && value.keys == %w[schema_version captured_at docker buildx builder]
        reject!("BUILD_TOOLCHAIN_IDENTITY_INVALID") unless
          value.fetch("schema_version") == "after-four-gate-c2-build-toolchain-identity-v1"
        Time.iso8601(value.fetch("captured_at"))
        docker = value.fetch("docker")
        reject!("BUILD_TOOLCHAIN_IDENTITY_INVALID") unless docker.is_a?(Hash) && docker.keys == %w[client server]
        validate_docker_component!(docker.fetch("client"), server: false)
        validate_docker_component!(docker.fetch("server"), server: true)
        buildx = value.fetch("buildx")
        reject!("BUILD_TOOLCHAIN_IDENTITY_INVALID") unless
          buildx.is_a?(Hash) && buildx.keys == %w[version git_commit] &&
            buildx.values.all? { |entry| entry.is_a?(String) && !entry.empty? }
        builder = value.fetch("builder")
        expected_builder_keys = %w[
          name driver node_name endpoint status buildkit_version worker_ids worker_labels platforms
        ]
        valid_builder = builder.is_a?(Hash) && builder.keys == expected_builder_keys
        valid_builder &&= builder.values_at("name", "driver", "node_name", "endpoint", "status", "buildkit_version").all? do |entry|
          entry.is_a?(String) && !entry.empty?
        end
        valid_builder &&= %w[worker_ids platforms].all? do |key|
          entries = builder.fetch(key, nil)
          entries.is_a?(Array) && !entries.empty? && entries == entries.sort && entries.uniq == entries &&
            entries.all? { |entry| entry.is_a?(String) && !entry.empty? }
        end
        labels = builder.fetch("worker_labels", nil)
        valid_builder &&= labels.is_a?(Hash) && labels.keys == labels.keys.sort &&
          labels.all? { |key, entry| key.is_a?(String) && !key.empty? && entry.is_a?(String) }
        reject!("BUILD_TOOLCHAIN_IDENTITY_INVALID") unless valid_builder
      end

      def docker_component(value)
        {
          "version" => value.fetch("Version"), "git_commit" => value.fetch("GitCommit"),
          "os" => value.fetch("Os"), "architecture" => value.fetch("Arch")
        }
      end

      def validate_docker_component!(value, server:)
        keys = %w[version git_commit os architecture]
        keys += ["platform_name"] if server
        reject!("BUILD_TOOLCHAIN_IDENTITY_INVALID") unless
          value.is_a?(Hash) && value.keys == keys &&
            value.values.all? { |entry| entry.is_a?(String) && !entry.empty? }
      end

      def successful_output(result)
        reject!("BUILD_TOOLCHAIN_CAPTURE_FAILED") unless result.exit_status == 0 && result.stderr.empty?
        result.stdout
      end

      def reject!(code)
        raise Failure.new(code, "Gate C2 build toolchain identity rejected", 10)
      end
    end
  end
end
