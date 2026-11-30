# frozen_string_literal: true

module AfterFour
  module GateC2
    module HostControls
      class Failure < StandardError
        attr_reader :code

        def initialize(code)
          @code = code
          super("Gate C2 host control rejected")
        end
      end
    end
  end
end
