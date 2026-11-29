module Platform
  module RestoreControl
    module Infrastructure
      class EvidenceCollectionFailure < Application::ControlFailure
        attr_reader :partial_result

        def initialize(message, partial_result: nil)
          @partial_result = partial_result
          super(message)
        end
      end
    end
  end
end
