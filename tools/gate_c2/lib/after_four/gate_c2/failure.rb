# frozen_string_literal: true

module AfterFour
  module GateC2
    class Failure < StandardError
      attr_reader :code, :exit_code

      def initialize(code, message, exit_code)
        super(message)
        @code = code
        @exit_code = exit_code
      end
    end
  end
end
