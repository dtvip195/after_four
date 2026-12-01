require "digest"
require "json"
require "open3"

module Platform
  module RestoreControl
    module Infrastructure
      class LocalProcessRestoreTool
        DEFAULT_MAXIMUM_OUTPUT_BYTES = 1_048_576

        def initialize(command_builder:, preflight:, postflight:, source_artifact:, target_attestation:,
          tool_name:, tool_version:, environment_builder: ->(_) { {} },
          command_descriptor_builder: nil, maximum_output_bytes: DEFAULT_MAXIMUM_OUTPUT_BYTES)
          @command_builder = command_builder
          @preflight = preflight
          @postflight = postflight
          @source_artifact = source_artifact
          @target_attestation = target_attestation
          @tool_name = tool_name
          @tool_version = tool_version
          @environment_builder = environment_builder
          @command_descriptor_builder = command_descriptor_builder || method(:default_command_descriptor)
          unless maximum_output_bytes.is_a?(Integer) && maximum_output_bytes.positive?
            raise ArgumentError, "maximum output bytes must be positive"
          end
          @maximum_output_bytes = maximum_output_bytes
        end

        def plan(context:)
          Application::RestorePlan.new(
            source_artifact: @source_artifact.call(context),
            target_attestation: @target_attestation.call(context)
          )
        end

        def invoke(context:)
          verify_plan!(context)
          command = @command_builder.call(context)
          environment = @environment_builder.call(context)
          evidence = { "target_preflight" => @preflight.call(context) }
          stdout, stderr, status, process_identity, output_limit_exceeded = capture(environment, command)
          verify_plan!(context)
          evidence["restore_execution"] = execution_evidence(
            context, command, stdout, stderr, status, output_limit_exceeded
          )
          exit_status = output_limit_exceeded ? 74 : status.exitstatus || 128 + status.termsig
          result = Application::RestoreInvocationResult.capture(
            process_identity:, exit_status:, evidence:
          )
          return result unless status.success? && !output_limit_exceeded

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

        def verify_plan!(context)
          expected = context.fetch(:restore_plan)
          observed = plan(context:)
          raise RestoreToolFailure, "restore source or target attestation changed" unless observed == expected
        end

        def capture(environment, command)
          stdin, stdout, stderr, wait_thread = Open3.popen3(environment, *command)
          stdin.close
          limit_state = { exceeded: false, mutex: Mutex.new }
          out_reader = Thread.new { capture_stream(stdout, wait_thread.pid, limit_state) }
          err_reader = Thread.new { capture_stream(stderr, wait_thread.pid, limit_state) }
          result = [ out_reader.value, err_reader.value, wait_thread.value, "local-pid:#{wait_thread.pid}" ]
          result << limit_state.fetch(:exceeded)
          result
        ensure
          stdout&.close
          stderr&.close
        end

        def capture_stream(stream, process_id, limit_state)
          digest = Digest::SHA256.new
          byte_size = 0
          loop do
            chunk = stream.readpartial(16_384)
            byte_size += chunk.bytesize
            digest.update(chunk)
            terminate_for_output_limit(process_id, limit_state) if byte_size > @maximum_output_bytes
          end
        rescue EOFError
          {
            "sha256" => digest.hexdigest,
            "byte_size" => byte_size,
            "limit_exceeded" => byte_size > @maximum_output_bytes
          }
        end

        def terminate_for_output_limit(process_id, limit_state)
          should_terminate = limit_state.fetch(:mutex).synchronize do
            next false if limit_state.fetch(:exceeded)

            limit_state[:exceeded] = true
            true
          end
          Process.kill("TERM", process_id) if should_terminate
        rescue Errno::ESRCH
          nil
        end

        def execution_evidence(context, command, stdout, stderr, status, output_limit_exceeded)
          descriptor = @command_descriptor_builder.call(context, command)
          command_digest = Digest::SHA256.hexdigest(JSON.generate(descriptor))
          content = JSON.generate(
            "executable" => File.basename(command.first),
            "command_digest" => command_digest,
            "exit_status" => status.exitstatus,
            "termination_signal" => status.termsig,
            "output_limit_exceeded" => output_limit_exceeded,
            "stdout" => stdout,
            "stderr" => stderr
          )
          {
            content:,
            validation_outcome: status.success? && !output_limit_exceeded ? "passed" : "failed",
            tool_metadata: {
              "tool" => @tool_name,
              "version" => @tool_version,
              "command_digest" => command_digest
            }
          }
        end

        def default_command_descriptor(_context, command)
          {
            "executable" => File.basename(command.first),
            "argument_count" => command.length - 1,
            "operation" => @tool_name
          }
        end
      end
    end
  end
end
