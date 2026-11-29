require "base64"
require "digest"
require "json"
require "open3"

module Platform
  module RestoreControl
    module Infrastructure
      class LocalProcessRestoreTool
        def initialize(command_builder:, preflight:, postflight:, tool_name:, tool_version:, environment_builder: ->(_) { {} })
          @command_builder = command_builder
          @preflight = preflight
          @postflight = postflight
          @tool_name = tool_name
          @tool_version = tool_version
          @environment_builder = environment_builder
        end

        def invoke(context:)
          command = @command_builder.call(context)
          environment = @environment_builder.call(context)
          evidence = { "target_preflight" => @preflight.call(context) }
          stdout, stderr, status, process_identity = capture(environment, command)
          evidence["restore_execution"] = execution_evidence(command, stdout, stderr, status)
          exit_status = status.exitstatus || 128 + status.termsig
          result = Application::RestoreInvocationResult.capture(
            process_identity:, exit_status:, evidence:
          )
          return result unless status.success?

          evidence.merge!(@postflight.call(context, result))
          Application::RestoreInvocationResult.capture(
            process_identity:, exit_status:, evidence:
          )
        rescue EvidenceCollectionFailure
          raise
        rescue Errno::ENOENT, SystemCallError => error
          raise RestoreToolFailure, "restore process could not be executed: #{error.class}"
        rescue StandardError => error
          raise EvidenceCollectionFailure.new(
            "post-restore evidence collection failed: #{error.class}", partial_result: result
          ) if result&.success?

          raise
        end

        private

        def capture(environment, command)
          stdin, stdout, stderr, wait_thread = Open3.popen3(environment, *command)
          stdin.close
          out_reader = Thread.new { stdout.read }
          err_reader = Thread.new { stderr.read }
          [ out_reader.value, err_reader.value, wait_thread.value, "local-pid:#{wait_thread.pid}" ]
        ensure
          stdout&.close
          stderr&.close
        end

        def execution_evidence(command, stdout, stderr, status)
          command_digest = Digest::SHA256.hexdigest(command.join("\0"))
          content = JSON.generate(
            "executable" => command.first,
            "command_digest" => command_digest,
            "exit_status" => status.exitstatus,
            "termination_signal" => status.termsig,
            "stdout_base64" => Base64.strict_encode64(stdout),
            "stderr_base64" => Base64.strict_encode64(stderr)
          )
          {
            content:,
            validation_outcome: status.success? ? "passed" : "failed",
            tool_metadata: {
              "tool" => @tool_name,
              "version" => @tool_version,
              "command_digest" => command_digest
            }
          }
        end
      end
    end
  end
end
