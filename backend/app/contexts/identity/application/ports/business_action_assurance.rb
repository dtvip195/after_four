module Identity
  module Application
    module Ports
      module BusinessActionAssurance
        class Result
          attr_reader :status, :evidence

          class << self
            def consumed(evidence) = new(:consumed, evidence)
            def insufficient = new(:insufficient)
            def unavailable = new(:unavailable)
          end

          def consumed? = status == :consumed
          def insufficient? = status == :insufficient
          def unavailable? = status == :unavailable

          private

          def initialize(status, evidence = nil)
            @status = status
            @evidence = evidence
            freeze
          end
        end

        def consume(**) = raise NotImplementedError
      end
    end
  end
end
