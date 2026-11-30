# frozen_string_literal: true

module AfterFour
  module GateC2
    class HostOrchestrator
      REVIEW_PENDING_STATUS = "EVIDENCE_READY_FOR_INDEPENDENT_REVIEW"
      Result = Data.define(:status, :evidence, :failure_code)

      def initialize(package:, authorization:, adapter:, condition_verifier: ConditionVerifier.new)
        @package = package
        @authorization = authorization
        @adapter = adapter
        @condition_verifier = condition_verifier
      end

      def run
        evidence = {}
        resources = @adapter.created_resources if @adapter.respond_to?(:created_resources)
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
        rescue Interrupt
          status = "FAIL"
          failure_code = "HOST_INTERRUPTED"
        ensure
          if resources && !resources.empty?
            evidence["cleanup"] = cleanup(resources)
            evidence["cleanup_verification"] = verify_cleanup(resources)
            unless evidence.fetch("cleanup").fetch("status") == "PASS" && evidence.fetch("cleanup_verification").fetch("status") == "PASS"
              status = "FAIL"
              failure_code = "CLEANUP_VERIFICATION_FAILED"
            end
          end
        end

        if status == "PASS"
          begin
            evidence["condition_verification"] = @condition_verifier.verify!(@adapter.condition_results)
            status = REVIEW_PENDING_STATUS
          rescue Failure => error
            status = "FAIL"
            failure_code = error.code
          end
        end

        Result.new(status: status, evidence: evidence.freeze, failure_code: failure_code)
      end

      private

      def require_pass!(stage, result)
        return result if result.fetch("status") == "PASS"

        raise Failure.new("#{stage.to_s.upcase}_FAILED", "Gate C2 stage failed", 40)
      end

      def cleanup(resources)
        @adapter.cleanup(resources)
      rescue Failure => error
        { "status" => "FAIL", "code" => error.code }
      end

      def verify_cleanup(resources)
        @adapter.verify_cleanup(resources)
      rescue Failure => error
        { "status" => "FAIL", "code" => error.code, "residuals" => [] }
      end
    end
  end
end
