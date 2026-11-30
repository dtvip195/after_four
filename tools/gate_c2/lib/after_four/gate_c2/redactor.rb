# frozen_string_literal: true

module AfterFour
  module GateC2
    class Redactor
      PATTERNS = [
        /postgres(?:ql)?:\/\/[^\s]+/i,
        /(?:password|passwd|pwd|token|secret)\s*[:=]\s*[^\s]+/i,
        /-----BEGIN [A-Z ]*PRIVATE KEY-----/
      ].freeze

      def initialize(secrets = [])
        @secrets = secrets.select { |secret| secret.is_a?(String) && !secret.empty? }.freeze
      end

      def redact(text)
        output = text.to_s.dup
        @secrets.each { |secret| output.gsub!(secret, "[REDACTED]") }
        PATTERNS.each { |pattern| output.gsub!(pattern, "[REDACTED]") }
        output
      end

      def secret_present?(text)
        @secrets.any? { |secret| text.include?(secret) } || PATTERNS.any? { |pattern| text.match?(pattern) }
      end
    end
  end
end
