module Orders
  module Infrastructure
    module Persistence
      class ActiveRecordOperationalUnitOfWork
        include Application::Ports::OperationalUnitOfWork

        def call(&)
          ActiveRecord::Base.transaction(isolation: :serializable, &)
        rescue ActiveRecord::SerializationFailure, ActiveRecord::Deadlocked
          raise Domain::Errors::RuleViolation.new(
            "concurrent_modification", "Operational recovery changed concurrently"
          )
        end
      end
    end
  end
end
