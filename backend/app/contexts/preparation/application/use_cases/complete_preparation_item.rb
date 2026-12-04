module Preparation
  module Application
    module UseCases
      class CompletePreparationItem
        def initialize(**dependencies)
          @executor = ExecutePreparationOperation.new(operation: :item_complete, **dependencies)
        end

        def call(**attributes)
          executor.call(**attributes)
        end

        private

        attr_reader :executor
      end
    end
  end
end
