# frozen_string_literal: true

module AfterFour
  module GateC2
    class CleanupVerifier
      def verify!(execution_id:, created_resources:, cleanup_results:, preexisting_resources:, post_cleanup_resources:)
        reject!("CLEANUP_RESOURCE_BINDING_INVALID") unless created_resources.all? { |resource| resource.fetch("execution_id") == execution_id }
        expected = created_resources.map { |resource| [ resource.fetch("kind"), resource.fetch("name") ] }.sort
        actual = cleanup_results.map { |resource| [ resource.fetch("kind"), resource.fetch("name") ] }.sort
        reject!("CLEANUP_RESULT_SET_INVALID") unless actual == expected
        reject!("CLEANUP_COMMAND_FAILED") unless cleanup_results.all? { |resource| resource.fetch("status") == "REMOVED" }
        residuals = created_resources.map { |resource| resource.fetch("name") } & post_cleanup_resources
        reject!("CLEANUP_RESIDUAL_RESOURCE") unless residuals.empty?
        missing_preexisting = preexisting_resources - post_cleanup_resources
        reject!("CLEANUP_PREEXISTING_RESOURCE_MISSING") unless missing_preexisting.empty?
        {
          "status" => "PASS",
          "execution_id" => execution_id,
          "removed" => created_resources.map { |resource| resource.fetch("name") }.sort,
          "residuals" => [],
          "preexisting_preserved" => preexisting_resources.sort
        }
      rescue KeyError
        reject!("CLEANUP_EVIDENCE_INVALID")
      end

      private

      def reject!(code)
        raise Failure.new(code, "Gate C2 cleanup verification rejected", 60)
      end
    end
  end
end
