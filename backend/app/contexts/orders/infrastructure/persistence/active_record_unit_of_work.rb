module Orders
  module Infrastructure
    module Persistence
      class ActiveRecordUnitOfWork
        include Application::Ports::UnitOfWork

        def initialize(isolation: nil)
          @isolation = isolation
        end

        def call(&block)
          if isolation && ApplicationRecord.connection.transaction_open?
            ensure_ambient_isolation!
            ApplicationRecord.transaction(&block)
          elsif isolation
            ApplicationRecord.transaction(isolation: isolation, &block)
          else
            ApplicationRecord.transaction(&block)
          end
        rescue ActiveRecord::SerializationFailure, ActiveRecord::Deadlocked => error
          raise Application::Ports::UnitOfWork::Conflict, error.message
        end

        private

        attr_reader :isolation

        def ensure_ambient_isolation!
          actual = ApplicationRecord.connection.select_value("SHOW transaction_isolation")
          required = isolation.to_s.tr("_", " ")
          return if actual == required

          raise Application::Ports::UnitOfWork::IncompatibleIsolation,
            "required #{required}; ambient transaction is #{actual}"
        end
      end
    end
  end
end
