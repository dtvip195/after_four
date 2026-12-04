module Orders
  module Infrastructure
    module Persistence
      class ActiveRecordUnitOfWork
        include Application::Ports::UnitOfWork

        def initialize(isolation: nil)
          @isolation = isolation
        end

        def call(&block)
          if isolation && !ApplicationRecord.connection.transaction_open?
            ApplicationRecord.transaction(isolation: isolation, &block)
          else
            ApplicationRecord.transaction(&block)
          end
        rescue ActiveRecord::SerializationFailure, ActiveRecord::Deadlocked => error
          raise Application::Ports::UnitOfWork::Conflict, error.message
        end

        private

        attr_reader :isolation
      end
    end
  end
end
