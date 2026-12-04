module Preparation
  module Application
    module UseCases
      class StartPreparationItem
        def initialize(**dependencies)
          @executor = ExecutePreparationOperation.new(operation: :item_start, **dependencies)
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
