# frozen_string_literal: true

module AfterFour
  module GateC2
    class DockerCLI
      RESOURCE_COMMANDS = {
        "container" => ["container", "ls", "--all", "--format", "{{.Names}}"],
        "network" => ["network", "ls", "--format", "{{.Name}}"],
        "volume" => ["volume", "ls", "--format", "{{.Name}}"]
      }.freeze

      def initialize(executor: ProcessExecutor.new)
        @executor = executor
      end

      def run(arguments, input: "", timeout_seconds: 60, allowed_statuses: [0])
        result = @executor.run(["docker", *arguments], input: input, timeout_seconds: timeout_seconds)
        return result if allowed_statuses.include?(result.exit_status)

        raise Failure.new("DOCKER_COMMAND_FAILED", "Gate C2 Docker command failed", 30)
      end

      def json(arguments, **options)
        JSON.parse(run(arguments, **options).stdout)
      rescue JSON::ParserError
        raise Failure.new("DOCKER_OUTPUT_INVALID", "Gate C2 Docker output rejected", 30)
      end

      def info
        json(["info", "--format", "{{json .}}"])
      end

      def version
        json(["version", "--format", "{{json .}}"])
      end

      def inspect_image(image)
        values = json(["image", "inspect", image])
        raise Failure.new("DOCKER_IMAGE_INSPECT_INVALID", "Gate C2 image inspection rejected", 30) unless values.is_a?(Array) && values.one?

        values.first
      end

      def names(kind)
        command = RESOURCE_COMMANDS.fetch(kind) do
          raise Failure.new("DOCKER_RESOURCE_KIND_INVALID", "Gate C2 Docker resource kind rejected", 30)
        end
        run(command).stdout.lines(chomp: true).reject(&:empty?).sort
      end
    end
  end
end
