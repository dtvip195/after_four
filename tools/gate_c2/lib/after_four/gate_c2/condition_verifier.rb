# frozen_string_literal: true

module AfterFour
  module GateC2
    class ConditionVerifier
      IDS = (1..15).map { |number| "C#{number.to_s.rjust(2, '0')}" }.freeze

      def verify!(results)
        reject!("CONDITION_RESULT_SET_INVALID") unless results.is_a?(Hash) && results.keys.sort == IDS
        IDS.each do |id|
          value = results.fetch(id)
          reject!("CONDITION_RESULT_INVALID") unless value.is_a?(Hash) && value.keys == %w[status evidence]
          reject!("CONDITION_FAILED") unless value.fetch("status") == "PASS"
          reject!("CONDITION_EVIDENCE_MISSING") unless value.fetch("evidence").is_a?(Hash) && !value.fetch("evidence").empty?
        end
        { "status" => "PASS", "conditions" => results }
      end

      private

      def reject!(code)
        raise Failure.new(code, "Gate C2 condition verification rejected", 40)
      end
    end
  end
end
