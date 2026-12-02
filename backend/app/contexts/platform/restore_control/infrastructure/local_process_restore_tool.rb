require "digest"
require "json"
require "open3"

module Platform
  module RestoreControl
    module Infrastructure
      class LocalProcessRestoreTool
        DEFAULT_MAXIMUM_OUTPUT_BYTES = 1_048_576
        DEFAULT_MAXIMUM_DURATION_SECONDS = 3_600
        DEFAULT_TERMINATION_GRACE_SECONDS = 10

        def initialize(command_builder:, preflight:, postflight:, source_artifact:, target_attestation:,
          tool_name:, tool_version:, environment_builder: ->(_) { {} },
          command_descriptor_builder: nil, maximum_output_bytes: DEFAULT_MAXIMUM_OUTPUT_BYTES,
          maximum_duration_seconds: DEFAULT_MAXIMUM_DURATION_SECONDS,
          termination_grace_seconds: DEFAULT_TERMINATION_GRACE_SECONDS)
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
          @maximum_duration_seconds = positive_duration(maximum_duration_seconds, "maximum duration")
          @termination_grace_seconds = positive_duration(termination_grace_seconds, "termination grace")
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
          stdout, stderr, status, process_identity, output_limit_exceeded, timed_out,
            termination_escalated = capture(environment, command)
          verify_plan!(context)
          evidence["restore_execution"] = execution_evidence(
            context, command, stdout, stderr, status, output_limit_exceeded, timed_out, termination_escalated
          )
          exit_status = if timed_out
            124
          elsif output_limit_exceeded
            74
          else
            status.exitstatus || 128 + status.termsig
          end
          result = Application::RestoreInvocationResult.capture(
            process_identity:, exit_status:, evidence:
          )
          return result unless status.success? && !output_limit_exceeded && !timed_out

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
          stdin, stdout, stderr, wait_thread = Open3.popen3(environment, *command, pgroup: true)
          stdin.close
          termination_state = {
            reason: nil,
            term_sent_at: nil,
            escalated: false,
            mutex: Mutex.new
          }
          out_reader = Thread.new { capture_stream(stdout, wait_thread.pid, termination_state) }
          err_reader = Thread.new { capture_stream(stderr, wait_thread.pid, termination_state) }
          status = wait_for_process(wait_thread, termination_state)
          readers = [ out_reader, err_reader ]
          close_output_readers(readers, wait_thread.pid, termination_state)
          snapshot = termination_snapshot(termination_state)
          [
            out_reader.value,
            err_reader.value,
            status,
            "local-pid:#{wait_thread.pid}",
            snapshot.fetch(:reason) == :output_limit,
            snapshot.fetch(:reason) == :timeout,
            snapshot.fetch(:escalated)
          ]
        ensure
          stdout&.close
          stderr&.close
        end

        def capture_stream(stream, process_id, termination_state)
          digest = Digest::SHA256.new
          byte_size = 0
          loop do
            chunk = stream.readpartial(16_384)
            byte_size += chunk.bytesize
            digest.update(chunk)
            request_termination(process_id, termination_state, :output_limit) if byte_size > @maximum_output_bytes
          end
        rescue EOFError
          {
            "sha256" => digest.hexdigest,
            "byte_size" => byte_size,
            "limit_exceeded" => byte_size > @maximum_output_bytes
          }
        end

        def wait_for_process(wait_thread, termination_state)
          deadline = monotonic_time + @maximum_duration_seconds
          loop do
            return wait_thread.value if wait_thread.join(0.01)

            now = monotonic_time
            request_termination(wait_thread.pid, termination_state, :timeout) if now >= deadline
            snapshot = termination_snapshot(termination_state)
            next unless snapshot.fetch(:reason)
            next if now - snapshot.fetch(:term_sent_at) < @termination_grace_seconds

            escalate_termination(wait_thread.pid, termination_state)
            unless wait_thread.join(@termination_grace_seconds)
              raise RestoreToolFailure, "restore process did not exit after forced termination"
            end
            return wait_thread.value
          end
        end

        def close_output_readers(readers, process_id, termination_state)
          return if readers.all? { |reader| reader.join(@termination_grace_seconds) }

          request_termination(process_id, termination_state, :timeout)
          return if readers.all? { |reader| reader.join(@termination_grace_seconds) }

          escalate_termination(process_id, termination_state)
          return if readers.all? { |reader| reader.join(@termination_grace_seconds) }

          raise RestoreToolFailure, "restore process output streams did not close after forced termination"
        end

        def request_termination(process_id, termination_state, reason)
          should_terminate = termination_state.fetch(:mutex).synchronize do
            next false if termination_state.fetch(:reason)

            termination_state[:reason] = reason
            termination_state[:term_sent_at] = monotonic_time
            true
          end
          signal_process_group("TERM", process_id) if should_terminate
        end

        def escalate_termination(process_id, termination_state)
          should_escalate = termination_state.fetch(:mutex).synchronize do
            next false if termination_state.fetch(:escalated)

            termination_state[:escalated] = true
            true
          end
          signal_process_group("KILL", process_id) if should_escalate
        end

        def signal_process_group(signal, process_id)
          Process.kill(signal, -process_id)
        rescue Errno::ESRCH
          nil
        end

        def termination_snapshot(termination_state)
          termination_state.fetch(:mutex).synchronize do
            termination_state.slice(:reason, :term_sent_at, :escalated)
          end
        end

        def monotonic_time
          Process.clock_gettime(Process::CLOCK_MONOTONIC)
        end

        def positive_duration(value, name)
          numeric = value.is_a?(Numeric) && value.positive? && value.to_f.finite?
          raise ArgumentError, "#{name} seconds must be positive" unless numeric

          value.to_f
        end

        def execution_evidence(context, command, stdout, stderr, status, output_limit_exceeded, timed_out,
          termination_escalated)
          descriptor = @command_descriptor_builder.call(context, command)
          command_digest = Digest::SHA256.hexdigest(JSON.generate(descriptor))
          content = JSON.generate(
            "executable" => File.basename(command.first),
            "command_digest" => command_digest,
            "exit_status" => status.exitstatus,
            "termination_signal" => status.termsig,
            "output_limit_exceeded" => output_limit_exceeded,
            "timed_out" => timed_out,
            "termination_escalated" => termination_escalated,
            "stdout" => stdout,
            "stderr" => stderr
          )
          {
            content:,
            validation_outcome: status.success? && !output_limit_exceeded && !timed_out ? "passed" : "failed",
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
