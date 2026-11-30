# frozen_string_literal: true

module AfterFour
  module GateC2
    class ProcessExecutor
      Result = Data.define(:argv, :stdout, :stderr, :exit_status)

      def initialize(redactor: Redactor.new, max_output_bytes: 8 * 1024 * 1024)
        @redactor = redactor
        @max_output_bytes = max_output_bytes
      end

      def run(argv, input: "", timeout_seconds: 60)
        validate_argv!(argv)
        stdin, child_stdout, child_stderr, wait_thread = Open3.popen3(*argv, pgroup: true)
        stdout_reader = Thread.new { bounded_read(child_stdout) }
        stderr_reader = Thread.new { bounded_read(child_stderr) }
        stdout_reader.report_on_exception = false
        stderr_reader.report_on_exception = false
        stdin.binmode
        stdin.write(input)
        stdin.close
        unless wait_thread.join(timeout_seconds)
          terminate_group(wait_thread)
          raise Failure.new("HOST_COMMAND_TIMEOUT", "Gate C2 host command timed out", 30)
        end
        Result.new(
          argv: argv.freeze,
          stdout: @redactor.redact(stdout_reader.value),
          stderr: @redactor.redact(stderr_reader.value),
          exit_status: wait_thread.value.exitstatus
        )
      rescue Failure
        raise
      rescue Timeout::Error
        raise Failure.new("HOST_COMMAND_TIMEOUT", "Gate C2 host command timed out", 30)
      rescue Errno::ENOENT
        raise Failure.new("HOST_COMMAND_UNAVAILABLE", "Gate C2 host command unavailable", 30)
      ensure
        stdin&.close unless stdin&.closed?
        child_stdout&.close unless child_stdout&.closed?
        child_stderr&.close unless child_stderr&.closed?
        stdout_reader&.kill
        stderr_reader&.kill
      end

      private

      def validate_argv!(argv)
        valid = argv.is_a?(Array) && !argv.empty? && argv.all? { |value| value.is_a?(String) && !value.include?("\0") }
        raise Failure.new("HOST_COMMAND_INVALID", "Gate C2 host command rejected", 30) unless valid
      end

      def bounded_read(io)
        bytes = io.read(@max_output_bytes + 1) || ""
        if bytes.bytesize > @max_output_bytes
          raise Failure.new("HOST_COMMAND_OUTPUT_EXCEEDED", "Gate C2 host command output exceeded", 30)
        end

        bytes
      end

      def terminate_group(wait_thread)
        return unless wait_thread&.alive?

        Process.kill("TERM", -wait_thread.pid)
        return if wait_thread.join(2)

        Process.kill("KILL", -wait_thread.pid)
        wait_thread.join(2)
      rescue Errno::ESRCH, Errno::ECHILD
        nil
      end
    end
  end
end
