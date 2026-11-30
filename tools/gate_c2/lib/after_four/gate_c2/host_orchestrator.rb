# frozen_string_literal: true

module AfterFour
  module GateC2
    class HostOrchestrator
      Result = Data.define(:status, :evidence, :failure_code)

      def initialize(package:, authorization:, adapter:)
        @package = package
        @authorization = authorization
        @adapter = adapter
      end

      def run
        evidence = {}
        resources = nil
        begin
          @authorization.validate!
          evidence["preflight"] = require_pass!(:preflight, @adapter.preflight(@package))
          evidence["images"] = require_pass!(:verify_images, @adapter.verify_images(@package))
          resources = @adapter.create_resources(@package)
          evidence["resources"] = resources
          evidence["database_bootstrap"] = require_pass!(:bootstrap_databases, @adapter.bootstrap_databases(@package))
          evidence["runner"] = require_pass!(:run_runner, @adapter.run_runner(@package))
          evidence["transfer"] = require_pass!(:transfer_evidence, @adapter.transfer_evidence(@package))
          status = "PASS"
          failure_code = nil
        rescue Failure => error
          status = error.exit_code == 10 ? "BLOCKED" : "FAIL"
          failure_code = error.code
        ensure
          if resources
            evidence["cleanup"] = @adapter.cleanup(resources)
            evidence["cleanup_verification"] = @adapter.verify_cleanup(resources)
            unless evidence.fetch("cleanup").fetch("status") == "PASS" && evidence.fetch("cleanup_verification").fetch("status") == "PASS"
              status = "FAIL"
              failure_code = "CLEANUP_VERIFICATION_FAILED"
            end
          end
        end

        Result.new(status: status, evidence: evidence.freeze, failure_code: failure_code)
      end

      private

      def require_pass!(stage, result)
        return result if result.fetch("status") == "PASS"

        raise Failure.new("#{stage.to_s.upcase}_FAILED", "Gate C2 stage failed", 40)
      end
    end
  end
end
