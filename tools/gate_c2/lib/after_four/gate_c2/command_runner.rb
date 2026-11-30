# frozen_string_literal: true

module AfterFour
  module GateC2
    class CommandRunner
      MAX_OUTPUT_BYTES = 8 * 1024 * 1024

      def initialize(plan: CommandPlan.new, redactor:, workdir:, timeout_seconds: 900)
        @plan = plan
        @redactor = redactor
        @workdir = workdir
        @timeout_seconds = timeout_seconds
      end

      def run(name, environment:)
        command = @plan.fetch(name)
        safe_environment = @plan.environment_for(name, environment)
        stdout = +""
        stderr = +""
        status = nil
        Timeout.timeout(@timeout_seconds) do
          Open3.popen3(safe_environment, *command, chdir: @workdir, unsetenv_others: true, pgroup: true) do |stdin, child_stdout, child_stderr, wait_thread|
            stdin.close
            stdout_reader = Thread.new { bounded_read(child_stdout) }
            stderr_reader = Thread.new { bounded_read(child_stderr) }
            status = wait_thread.value
            stdout = stdout_reader.value
            stderr = stderr_reader.value
          end
        end
        result = {
          "command_id" => name,
          "status" => status.success? ? "PASS" : "FAIL",
          "exit_status" => status.exitstatus,
          "stdout" => @redactor.redact(stdout),
          "stderr" => @redactor.redact(stderr)
        }
        raise Failure.new("COMMAND_FAILED", "Gate C2 allowlisted command failed", 40) unless status.success?

        result
      rescue Timeout::Error
        raise Failure.new("COMMAND_TIMEOUT", "Gate C2 allowlisted command timed out", 40)
      end

      private

      def bounded_read(io)
        bytes = io.read(MAX_OUTPUT_BYTES + 1)
        raise Failure.new("COMMAND_OUTPUT_EXCEEDED", "Gate C2 command output exceeded", 40) if bytes.bytesize > MAX_OUTPUT_BYTES

        bytes
      end
    end
  end
end
